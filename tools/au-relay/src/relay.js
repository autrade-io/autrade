// The relay's logic, without HTTP. server.js wraps it.
import { ChallengeStore, parseChallengeText } from "./challenge.js";
import { checkAuBalance } from "./au-balance.js";
import { ALG, auRefFor, normalizeTakerKey, publicKeyHexFromSecret, signAttestation } from "./attestation.js";
import { decimalAuToBaseUnits } from "./au-rpc-client.js";

export const DEFAULTS = Object.freeze({
  minAu: "0.001",
  minConfirmations: 6,
  coinbaseMaturity: 100,
  challengeTtlSec: 300,
  attestationTtlSec: 600,
  expectedChain: "main",
  // How many different taker keys one AU address may vouch for in 24 hours.
  maxTakerKeysPerAddressPerDay: 3
});

export class RelayError extends Error {
  constructor(code, status = 400) {
    super(code);
    this.code = code;
    this.status = status;
  }
}

export class AuRelay {
  constructor({ rpc, key, options = {}, now = () => Math.floor(Date.now() / 1000) }) {
    if (!rpc) throw new Error("rpc is required");
    if (!key || !key.kid || !/^[0-9a-f]{64}$/.test(key.secretKeyHex || "")) throw new Error("a relay key {kid, secretKeyHex} is required");
    this.rpc = rpc;
    this.key = { ...key, publicKeyHex: publicKeyHexFromSecret(key.secretKeyHex) };
    this.opt = { ...DEFAULTS, ...options };
    this.minBaseUnits = decimalAuToBaseUnits(this.opt.minAu);
    this.now = now;
    this.challenges = new ChallengeStore({ ttlSec: this.opt.challengeTtlSec });
    this.vouches = new Map(); // address -> Map(takerKey -> lastSec)
  }

  keysDocument() {
    return {
      status: "live",
      live: true,
      format: {
        kid: "key id that an attestation names in its kid field",
        alg: "ES256K (secp256k1 ECDSA over SHA-256)",
        public_key: "compressed secp256k1 public key, hex",
        valid_from: "unix seconds",
        valid_until: "unix seconds or null"
      },
      keys: [{ kid: this.key.kid, alg: ALG, public_key: this.key.publicKeyHex, valid_from: this.key.validFrom ?? 0, valid_until: null }]
    };
  }

  createChallenge({ address, takerKey }) {
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    try {
      return this.challenges.issue({ address, takerKey: tk, nowSec: this.now() });
    } catch (err) {
      if (err.code === "BUSY") throw new RelayError("BUSY", 503);
      throw err;
    }
  }

  async attest({ challengeId, signature, outpoints = null }) {
    const nowSec = this.now();
    if (typeof signature !== "string" || signature.length < 80 || signature.length > 120) throw new RelayError("BAD_SIGNATURE_FORMAT");
    const taken = this.challenges.take(challengeId, nowSec);
    if (!taken.ok) throw new RelayError(taken.reason);
    const parsed = parseChallengeText(taken.rec.text);
    if (!parsed.ok) throw new RelayError(parsed.reason);
    const { address, takerKey, expiresAt } = parsed.fields;
    if (nowSec >= expiresAt) throw new RelayError("CHALLENGE_EXPIRED");

    let sigOk = false;
    try {
      sigOk = (await this.rpc.verifyMessage(address, signature, taken.rec.text)) === true;
    } catch {
      sigOk = false;
    }
    if (!sigOk) throw new RelayError("INVALID_SIGNATURE");

    this.#checkVouchLimit(address, takerKey, nowSec);

    const bal = await checkAuBalance({
      rpc: this.rpc,
      address,
      outpoints,
      minConfirmations: this.opt.minConfirmations,
      coinbaseMaturity: this.opt.coinbaseMaturity,
      expectedChain: this.opt.expectedChain
    });
    if (!bal.ok) {
      // The signature was good, so let the holder retry these two without signing again.
      if (bal.reason === "CHAIN_TIP_CHANGED_TRY_AGAIN" || bal.reason === "NEED_OUTPOINTS") this.challenges.open.set(challengeId, taken.rec);
      throw new RelayError(bal.reason, bal.reason === "CHAIN_TIP_CHANGED_TRY_AGAIN" ? 503 : 400);
    }

    const eligible = bal.matureBaseUnits >= this.minBaseUnits;
    const attestation = signAttestation(
      { takerKey, auRef: auRefFor(address), eligible, issuedAt: nowSec, expiresAt: nowSec + this.opt.attestationTtlSec },
      { kid: this.key.kid, secretKeyHex: this.key.secretKeyHex }
    );
    if (eligible) this.#recordVouch(address, takerKey, nowSec);
    return { attestation, counted: bal.counts };
  }

  #checkVouchLimit(address, takerKey, nowSec) {
    const m = this.vouches.get(address);
    if (!m) return;
    for (const [k, t] of m) if (nowSec - t >= 86400) m.delete(k);
    if (!m.has(takerKey) && m.size >= this.opt.maxTakerKeysPerAddressPerDay) throw new RelayError("ADDRESS_VOUCH_LIMIT", 429);
  }

  #recordVouch(address, takerKey, nowSec) {
    if (!this.vouches.has(address)) this.vouches.set(address, new Map());
    this.vouches.get(address).set(takerKey, nowSec);
  }
}
