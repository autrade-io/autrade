// The relay's logic, without HTTP. server.js wraps it.
import { ChallengeStore, parseChallengeText } from "./challenge.js";
import { checkAuBalance } from "./au-balance.js";
import { ALG, auRefFor, normalizeTakerKey, publicKeyHexFromSecret, signAttestation } from "./attestation.js";
import { decimalAuToBaseUnits } from "./au-rpc-client.js";
import { MemoryVouchStore } from "./vouch-store.js";
import { BalanceCache, ConcurrencyGate, SlidingWindowLimiter } from "./limits.js";
import { AU_P2PKH_VERSION, verifySignedMessage } from "./message-sig.js";

export const DEFAULTS = Object.freeze({
  minAu: "0.001",
  minConfirmations: 6,
  coinbaseMaturity: 100,
  challengeTtlSec: 300,
  attestationTtlSec: 600,
  expectedChain: "main",
  // How many different taker keys one AU address may vouch for in 24 hours.
  maxTakerKeysPerAddressPerDay: 3,
  // A good balance result is reused for this long (0 turns the cache off).
  // A discount may last a few minutes after AU moves; this leans toward
  // protecting the node.
  balanceCacheSec: 300,
  // Requests that name one AU address, from all callers together.
  addressRequestsPerMinute: 12,
  // Node checks at once, and how many may wait; the rest get BUSY.
  maxConcurrentNodeChecks: 4,
  nodeQueueMax: 50,
  // Node checks per minute from all callers together, so many IP addresses
  // or many AU addresses cannot overload the node.
  nodeChecksPerMinute: 120,
  // P2PKH version byte for the local signature check (AU mainnet: 0).
  p2pkhVersion: AU_P2PKH_VERSION
});

// What a caller should do with each error code.
//   service_unavailable: the relay or its AU node could not answer. Retry
//     later; meanwhile trade at the standard 0.10%.
//   rate_limited: too many requests. Same as above.
//   verification_failed: the proof itself is not good (signature, expiry,
//     unknown or used challenge, unknown link). No discount; 0.10%.
//   needs_outpoints: send the address's coins (listunspent) and try again.
//   bad_request: the request is malformed.
const KINDS = {
  service_unavailable: ["NODE_UNAVAILABLE", "NODE_AUTH_FAILED", "NODE_NOT_ON_AU_MAINNET", "BUSY", "CHAIN_TIP_CHANGED_TRY_AGAIN", "SCAN_FAILED"],
  rate_limited: ["RATE_LIMITED", "ADDRESS_RATE_LIMITED", "ADDRESS_VOUCH_LIMIT"],
  verification_failed: ["INVALID_SIGNATURE", "BAD_SIGNATURE_FORMAT", "CHALLENGE_EXPIRED", "UNKNOWN_OR_USED_CHALLENGE", "NOT_LINKED"],
  needs_outpoints: ["NEED_OUTPOINTS"]
};
export function errorKind(code) {
  for (const [kind, codes] of Object.entries(KINDS)) if (codes.includes(code)) return kind;
  if (/^CHALLENGE_/.test(String(code))) return "verification_failed";
  return "bad_request";
}

export class RelayError extends Error {
  constructor(code, status = 400) {
    super(code);
    this.code = code;
    this.status = status;
  }
  get kind() {
    return errorKind(this.code);
  }
}

export class AuRelay {
  constructor({ rpc, key, options = {}, now = () => Math.floor(Date.now() / 1000), vouchStore = null }) {
    if (!rpc) throw new Error("rpc is required");
    if (!key || !key.kid || !/^[0-9a-f]{64}$/.test(key.secretKeyHex || "")) throw new Error("a relay key {kid, secretKeyHex} is required");
    this.rpc = rpc;
    this.key = { ...key, publicKeyHex: publicKeyHexFromSecret(key.secretKeyHex) };
    this.opt = { ...DEFAULTS, ...options };
    this.minBaseUnits = decimalAuToBaseUnits(this.opt.minAu);
    this.now = now;
    this.challenges = new ChallengeStore({ ttlSec: this.opt.challengeTtlSec });
    // Pass a SqliteVouchStore in production so the daily limit survives restarts.
    this.vouchStore = vouchStore || new MemoryVouchStore();
    this.addressLimiter = new SlidingWindowLimiter({ limit: this.opt.addressRequestsPerMinute, windowMs: 60000 });
    this.balanceCache = new BalanceCache({ ttlMs: this.opt.balanceCacheSec * 1000 });
    this.nodeGate = new ConcurrencyGate({ max: this.opt.maxConcurrentNodeChecks, queueMax: this.opt.nodeQueueMax });
    this.nodeRate = new SlidingWindowLimiter({ limit: this.opt.nodeChecksPerMinute, windowMs: 60000, maxKeys: 1 });
  }

  #limitAddress(address) {
    if (!this.addressLimiter.allow(`addr:${address}`, this.now() * 1000)) throw new RelayError("ADDRESS_RATE_LIMITED", 429);
  }

  /** Runs one node call through the gate; a node that does not answer is a service problem. */
  async #node(task) {
    if (!this.nodeRate.allow("all", this.now() * 1000)) throw new RelayError("BUSY", 503);
    try {
      return await this.nodeGate.run(task);
    } catch (err) {
      if (err instanceof RelayError) throw err;
      if (err && err.code === "BUSY") throw new RelayError("BUSY", 503);
      throw new RelayError(/authentication failed|HTTP 401/i.test(String(err && err.message)) ? "NODE_AUTH_FAILED" : "NODE_UNAVAILABLE", 503);
    }
  }

  /** Balance with the cache and in-flight joining: a burst on one address reaches the node once. */
  #balance({ address, outpoints }) {
    const opKey = Array.isArray(outpoints) && outpoints.length
      ? outpoints.map((o) => `${String(o && o.txid).toLowerCase()}:${o && o.vout}`).sort().join(",")
      : "scan";
    return this.balanceCache.get(`${address}|${opKey}`, this.now() * 1000, () => this.#node(() => checkAuBalance({
      rpc: this.rpc,
      address,
      outpoints,
      minConfirmations: this.opt.minConfirmations,
      coinbaseMaturity: this.opt.coinbaseMaturity,
      expectedChain: this.opt.expectedChain
    })));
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
    this.#limitAddress(address);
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
    this.#limitAddress(address);

    // Checked here first, for both kinds of AurumCoin wallet (see
    // message-sig.js). Only when that says no is the node asked.
    let sigOk = verifySignedMessage(address, signature, taken.rec.text, { version: this.opt.p2pkhVersion });
    if (!sigOk) try {
      sigOk = await this.#node(async () => {
        try {
          return (await this.rpc.verifyMessage(address, signature, taken.rec.text)) === true;
        } catch (err) {
          // The node answered with an error (for example a malformed
          // signature): the signature is not valid. No answer at all is a
          // node problem, reported as NODE_UNAVAILABLE.
          if (!/^RPC error for /.test(String(err && err.message))) throw err;
          return false;
        }
      });
    } catch (err) {
      // The node did not answer: the holder may retry with the same signature.
      this.challenges.open.set(challengeId, taken.rec);
      throw err;
    }
    if (!sigOk) throw new RelayError("INVALID_SIGNATURE");

    const limit = this.opt.maxTakerKeysPerAddressPerDay;
    // The daily limit counts new links only; a pair that is already linked
    // signs again freely.
    const alreadyLinked = this.vouchStore.hasLink({ address, takerKey });
    if (!alreadyLinked && !this.vouchStore.wouldAllow({ address, takerKey, limit, nowSec })) throw new RelayError("ADDRESS_VOUCH_LIMIT", 429);

    let bal;
    try {
      bal = await this.#balance({ address, outpoints });
    } catch (err) {
      this.challenges.open.set(challengeId, taken.rec); // node problem: retry without signing again
      throw err;
    }
    if (!bal.ok) {
      // The signature was good, so let the holder retry without signing again.
      if (errorKind(bal.reason) !== "bad_request") this.challenges.open.set(challengeId, taken.rec);
      throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    }

    const out = this.#issue({ address, takerKey, bal, nowSec });
    // Link the pair when the address holds enough AU (or will, once its
    // newest coins have enough confirmations). Check and record in one
    // step: another request for the same address may have finished while
    // this one waited for the node.
    if (!alreadyLinked && (out.attestation.eligible || out.waitForConfirmations)) {
      if (!this.vouchStore.tryRecord({ address, takerKey, limit, nowSec })) throw new RelayError("ADDRESS_VOUCH_LIMIT", 429);
      this.vouchStore.addLink({ address, takerKey, nowSec });
    }
    return { ...out, linked: alreadyLinked || out.attestation.eligible || out.waitForConfirmations };
  }

  /**
   * A fresh attestation for a pair that signed before, with no new
   * signature. The balance is checked again each time. The attestation is
   * bound to takerKey, so it helps nobody but that taker.
   */
  async renew({ address, takerKey, outpoints = null }) {
    const nowSec = this.now();
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    this.#limitAddress(address);
    if (!this.vouchStore.hasLink({ address, takerKey: tk })) throw new RelayError("NOT_LINKED", 404);
    const bal = await this.#balance({ address, outpoints });
    if (!bal.ok) throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    return { ...this.#issue({ address, takerKey: tk, bal, nowSec }), linked: true };
  }

  /**
   * The address's AU, for a wallet screen. Read only: no attestation, no
   * link, no signature. Same rules as the discount (6 confirmations, mined
   * coins 100, confirmed chain only), the same limits and the same cache.
   */
  async balance({ address, outpoints = null }) {
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    this.#limitAddress(address);
    const bal = await this.#balance({ address, outpoints });
    if (!bal.ok) throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    const fmt = (v) => {
      const s = v.toString().padStart(9, "0");
      return `${s.slice(0, -8)}.${s.slice(-8)}`.replace(/\.?0+$/, "") || "0";
    };
    const mature = bal.matureBaseUnits;
    const immature = bal.immatureBaseUnits ?? 0n;
    return {
      address,
      confirmed_au: fmt(mature),
      waiting_au: fmt(immature),
      meets_minimum: mature >= this.minBaseUnits,
      minimum_au: this.opt.minAu,
      check: {
        block_height: bal.height,
        confirmations: { required: this.opt.minConfirmations, required_mined: this.opt.coinbaseMaturity, lowest_counted: bal.lowestConfirmations ?? null },
        source_mode: bal.sourceMode,
        cached: Boolean(bal.cached),
        checked_at: Math.floor((bal.checkedAtMs ?? this.now() * 1000) / 1000)
      }
    };
  }

  /**
   * Removes a link. It takes the AU address and the taker key: only someone
   * who knows which AU address belongs to which wallet can do it, and the
   * worst they can do is make the owner sign once more. It does not free a
   * slot in the daily limit.
   */
  unlink({ address, takerKey }) {
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    this.#limitAddress(address);
    return { unlinked: this.vouchStore.removeLink({ address, takerKey: tk }) };
  }

  #issue({ address, takerKey, bal, nowSec }) {
    const eligible = bal.matureBaseUnits >= this.minBaseUnits;
    const attestation = signAttestation(
      { takerKey, auRef: auRefFor(address), eligible, issuedAt: nowSec, expiresAt: nowSec + this.opt.attestationTtlSec },
      { kid: this.key.kid, secretKeyHex: this.key.secretKeyHex }
    );
    // True when the address would qualify once its newest coins have enough
    // confirmations, so the app can say "try again in a few blocks".
    const waitForConfirmations = !eligible && bal.matureBaseUnits + (bal.immatureBaseUnits ?? 0n) >= this.minBaseUnits;
    const result = eligible ? "eligible" : waitForConfirmations ? "waiting_for_confirmations" : "not_eligible";
    const check = {
      block_height: bal.height,
      confirmations: { required: this.opt.minConfirmations, required_mined: this.opt.coinbaseMaturity, lowest_counted: bal.lowestConfirmations ?? null },
      source_mode: bal.sourceMode,
      cached: Boolean(bal.cached),
      checked_at: Math.floor((bal.checkedAtMs ?? nowSec * 1000) / 1000)
    };
    return { attestation, counted: bal.counts, waitForConfirmations, result, check };
  }
}
