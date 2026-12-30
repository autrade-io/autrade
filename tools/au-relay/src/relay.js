// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The relay's logic, without HTTP. server.js wraps it.
import { ChallengeStore, parseChallengeText } from "./challenge.js";
import { checkAuBalance } from "./au-balance.js";
import { createHash, randomBytes } from "node:crypto";
import { ALG, auRefFor, auRefKeyFor, normalizeTakerKey, publicKeyHexFromSecret, signAttestation } from "./attestation.js";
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
  maxLinkedWalletsPerAddress: 3, // at once; a new signed link replaces the oldest
  // A good balance result is reused for this long (0 turns the cache off).
  // A discount may last a few minutes after AU moves; this leans toward
  // protecting the node.
  balanceCacheSec: 300,
  // Per minute and per AU address, from all callers together. Each kind of
  // request counts on its own, and only after it shows it may: an attest
  // only once its signature is good, a renew or unlink only with the link's
  // token (counted per link). So nobody who lacks the AU key or the link
  // token can use up the limit the address's holder relies on. The
  // read-only balance has its own count. Challenges are not counted per
  // address: they cost the relay nothing (see challenge.js).
  addressRequestsPerMinute: 12,
  // Node checks at once, and how many may wait; the rest get BUSY.
  maxConcurrentNodeChecks: 4,
  nodeQueueMax: 50,
  // Node checks per minute from all callers together, so many IP addresses
  // or many AU addresses cannot overload the node.
  nodeChecksPerMinute: 120,
  // A separate node budget for renewals of linked wallets, so requests that
  // anyone can send (balance, new proofs) cannot use up what linked wallets
  // need to keep their discount.
  renewNodeChecksPerMinute: 120,
  // P2PKH version byte for the local signature check (AU mainnet: 0).
  p2pkhVersion: AU_P2PKH_VERSION
});

/** A restore id: 64 lower-case hex characters the app derives from the recovery phrase. */
const RESTORE_ID = /^[0-9a-f]{64}$/;
/** A restore box: base64 of nonce, AES-GCM ciphertext and tag; the relay never opens it. */
const RESTORE_BOX = /^[A-Za-z0-9+/]{40,256}={0,2}$/;

/**
 * True when both restore fields are well formed (both or neither may be sent).
 * @param {unknown} id
 * @param {unknown} box
 * @returns {boolean}
 */
function validRestore(id, box) {
  return typeof id === "string" && RESTORE_ID.test(id) && typeof box === "string" && RESTORE_BOX.test(box);
}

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
/**
 * Maps a relay error code to what the caller should do with it.
 * @param {string} code Error code such as BUSY or INVALID_SIGNATURE.
 * @returns {string} service_unavailable, rate_limited, verification_failed,
 *   needs_outpoints or bad_request. Any CHALLENGE_* code is verification_failed.
 */
export function errorKind(code) {
  for (const [kind, codes] of Object.entries(KINDS)) if (codes.includes(code)) return kind;
  if (/^CHALLENGE_/.test(String(code))) return "verification_failed";
  return "bad_request";
}

/** Error with a fixed code and an HTTP status, sent back to the caller as is. */
export class RelayError extends Error {
  /**
   * @param {string} code Fixed error code (also the message).
   * @param {number} [status] HTTP status (default 400).
   */
  constructor(code, status = 400) {
    super(code);
    this.code = code;
    this.status = status;
  }
  /** @returns {string} The error's kind, from errorKind(). */
  get kind() {
    return errorKind(this.code);
  }
}

/**
 * The relay: issues challenges, checks the signature and the AU balance, and
 * signs short-lived discount attestations. Holds no plain AU address on disk:
 * links are stored as hashes by the vouch store.
 */
export class AuRelay {
  /**
   * @param {object} deps rpc (read-only AU RPC client), key ({kid,
   *   secretKeyHex, validFrom?}), options (overrides for DEFAULTS), now
   *   (function returning unix seconds) and vouchStore (defaults to memory).
   * @throws {Error} When rpc is missing or the key is not a 32-byte hex secret.
   */
  constructor({ rpc, key, options = {}, now = () => Math.floor(Date.now() / 1000), vouchStore = null }) {
    if (!rpc) throw new Error("rpc is required");
    if (!key || !key.kid || !/^[0-9a-f]{64}$/.test(key.secretKeyHex || "")) throw new Error("a relay key {kid, secretKeyHex} is required");
    this.rpc = rpc;
    this.key = { ...key, publicKeyHex: publicKeyHexFromSecret(key.secretKeyHex) };
    this.auRefKey = auRefKeyFor(key.secretKeyHex);
    this.opt = { ...DEFAULTS, ...options };
    this.minBaseUnits = decimalAuToBaseUnits(this.opt.minAu);
    this.now = now;
    // The challenge HMAC key comes from the relay key, so open challenges
    // stay good across a restart and differ between relays.
    this.challenges = new ChallengeStore({
      ttlSec: this.opt.challengeTtlSec,
      secret: createHash("sha256").update("autrade-challenge-key\n").update(Buffer.from(key.secretKeyHex, "hex")).digest()
    });
    // Pass a SqliteVouchStore in production so the daily limit survives restarts.
    this.vouchStore = vouchStore || new MemoryVouchStore();
    this.addressLimiter = new SlidingWindowLimiter({ limit: this.opt.addressRequestsPerMinute, windowMs: 60000 });
    this.balanceCache = new BalanceCache({ ttlMs: this.opt.balanceCacheSec * 1000 });
    this.nodeGate = new ConcurrencyGate({ max: this.opt.maxConcurrentNodeChecks, queueMax: this.opt.nodeQueueMax });
    // The node runs one scantxoutset at a time and refuses a second one, so
    // the relay queues them.
    this.scanGate = new ConcurrencyGate({ max: 1, queueMax: this.opt.nodeQueueMax });
    this.nodeRate = new SlidingWindowLimiter({ limit: this.opt.nodeChecksPerMinute, windowMs: 60000, maxKeys: 1 });
    this.renewNodeRate = new SlidingWindowLimiter({ limit: this.opt.renewNodeChecksPerMinute, windowMs: 60000, maxKeys: 1 });
  }

  /**
   * Counts one request of one kind for an AU address across all callers.
   * @param {string} kind attest, balance or link (renew and unlink, which
   *   also name the taker key).
   * @param {string} key The address, or the address and taker key for a link.
   * @throws {RelayError} ADDRESS_RATE_LIMITED (429) when over the per-minute limit.
   */
  #limitAddress(kind, key) {
    if (!this.addressLimiter.allow(`${kind}:${key}`, this.now() * 1000)) throw new RelayError("ADDRESS_RATE_LIMITED", 429);
  }

  /**
   * Runs one node call through the gate; a node that does not answer is a service problem.
   * @param {function(): Promise} task Node call.
   * @param {string} [budget] "renew" for renewals of a linked wallet, which
   *   have their own node budget; anything else uses the shared one.
   * @returns {Promise} The task's result.
   * @throws {RelayError} BUSY (503) when over the node rate or queue limit,
   *   NODE_AUTH_FAILED or NODE_UNAVAILABLE (503) when the node fails.
   */
  async #node(task, budget = "shared") {
    const rate = budget === "renew" ? this.renewNodeRate : this.nodeRate;
    if (!rate.allow("all", this.now() * 1000)) throw new RelayError("BUSY", 503);
    try {
      return await this.nodeGate.run(task);
    } catch (err) {
      if (err instanceof RelayError) throw err;
      if (err && err.code === "BUSY") throw new RelayError("BUSY", 503);
      throw new RelayError(/authentication failed|HTTP 401/i.test(String(err && err.message)) ? "NODE_AUTH_FAILED" : "NODE_UNAVAILABLE", 503);
    }
  }

  /**
   * Balance with the cache and in-flight joining: a burst on one address reaches the node once.
   * @param {object} req address, optional outpoints [{txid, vout}] and
   *   budget (see #node).
   * @returns {Promise<object>} checkAuBalance result plus cached and checkedAtMs.
   * @throws {RelayError} From #node when the node cannot answer.
   */
  #balance({ address, outpoints, budget = "shared" }) {
    const opKey = Array.isArray(outpoints) && outpoints.length
      ? outpoints.map((o) => `${String(o && o.txid).toLowerCase()}:${o && o.vout}`).sort().join(",")
      : "scan";
    return this.balanceCache.get(`${address}|${opKey}`, this.now() * 1000, () => this.#node(() => checkAuBalance({
      rpc: this.#scanQueuedRpc(),
      address,
      outpoints,
      minConfirmations: this.opt.minConfirmations,
      coinbaseMaturity: this.opt.coinbaseMaturity,
      expectedChain: this.opt.expectedChain
    }), budget));
  }

  /**
   * The public key document callers use to verify attestations
   * (relay-keys.json format). Holds the public key only, never the secret.
   * @returns {object}
   */
  /**
   * The RPC client with scantxoutset queued one at a time. If the node still
   * says a scan is in progress (another program scanning), it waits a second
   * and tries again, up to three times.
   * @returns {object}
   */
  #scanQueuedRpc() {
    const rpc = this.rpc;
    const gate = this.scanGate;
    const wrapped = Object.create(rpc);
    wrapped.scanTxOutsetStart = (descriptors) => gate.run(async () => {
      for (let attempt = 0; ; attempt++) {
        try {
          return await rpc.scanTxOutsetStart(descriptors);
        } catch (err) {
          if (attempt >= 3 || !/scan already in progress/i.test(String(err && err.message))) throw err;
          await new Promise((r) => setTimeout(r, 1000));
        }
      }
    });
    return wrapped;
  }

  /** The public keys document at /v1/keys: the relay's keys and the attestation format. */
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

  /**
   * Issues a challenge for an AU address and a taker key.
   * @param {object} req address (base58, 25-40 characters) and takerKey.
   * @returns {{challengeId: string, message: string, expiresAt: number}}
   * @throws {RelayError} BAD_TAKER_KEY or BAD_ADDRESS.
   */
  createChallenge({ address, takerKey }) {
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    // Not counted per address: a challenge stores nothing and proves
    // nothing, so a flood of them cannot block the address's holder.
    return this.challenges.issue({ address, takerKey: tk, nowSec: this.now() });
  }

  /**
   * Redeems a signed challenge: checks the signature (offline first, then the
   * node), the daily per-address taker-key limit and the AU balance, then
   * signs an attestation and links the address to the taker key when it
   * qualifies. If the node does not answer, the challenge is put back so the
   * holder can retry without signing again.
   * @param {object} req challengeId, signature (base64) and optional outpoints.
   * @returns {Promise<object>} attestation, counted, waitForConfirmations,
   *   result, check and linked.
   * @throws {RelayError} BAD_SIGNATURE_FORMAT, challenge errors,
   *   INVALID_SIGNATURE, ADDRESS_VOUCH_LIMIT, balance errors or node errors.
   */
  async attest({ challengeId, signature, outpoints = null, previousLinkToken = null, restoreId = null, restoreBox = null }) {
    const nowSec = this.now();
    if (typeof signature !== "string" || signature.length < 80 || signature.length > 120) throw new RelayError("BAD_SIGNATURE_FORMAT");
    const taken = this.challenges.check(challengeId, nowSec);
    if (!taken.ok) throw new RelayError(taken.reason);
    const parsed = parseChallengeText(taken.rec.text);
    if (!parsed.ok) throw new RelayError(parsed.reason);
    const { address, takerKey, expiresAt } = parsed.fields;
    if (nowSec >= expiresAt) throw new RelayError("CHALLENGE_EXPIRED");

    // Checked here first, for both kinds of AurumCoin wallet (see
    // message-sig.js). Only when that says no is the node asked.
    let sigOk = verifySignedMessage(address, signature, taken.rec.text, { version: this.opt.p2pkhVersion });
    if (!sigOk) {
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
    }
    // If the node did not answer, the error above leaves the challenge
    // unused, so the holder may retry with the same signature.
    if (!sigOk) throw new RelayError("INVALID_SIGNATURE");
    // The signature is good: only now does the request count for this
    // address, and only now is the challenge used up.
    this.#limitAddress("attest", address);
    if (!this.challenges.claim(taken.rec, nowSec)) throw new RelayError("UNKNOWN_OR_USED_CHALLENGE");

    const limit = this.opt.maxTakerKeysPerAddressPerDay;
    // The daily limit counts new links only; a pair that is already linked
    // signs again freely.
    const alreadyLinked = this.vouchStore.hasLink({ address, takerKey });
    if (!alreadyLinked && !this.vouchStore.wouldAllow({ address, takerKey, limit, nowSec })) throw new RelayError("ADDRESS_VOUCH_LIMIT", 429);

    let bal;
    try {
      bal = await this.#balance({ address, outpoints });
    } catch (err) {
      this.challenges.release(taken.rec); // node problem: retry without signing again
      throw err;
    }
    if (!bal.ok) {
      // The signature was good, so let the holder retry without signing again.
      if (errorKind(bal.reason) !== "bad_request") this.challenges.release(taken.rec);
      throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    }

    const out = this.#issue({ address, takerKey, bal, nowSec });
    // Link the pair when the address holds enough AU (or will, once its
    // newest coins have enough confirmations). Check and record in one
    // step: another request for the same address may have finished while
    // this one waited for the node, and may have replaced this pair's link,
    // so look again: a pair that lost its link counts as new.
    const stillLinked = alreadyLinked && this.vouchStore.hasLink({ address, takerKey });
    const linked = stillLinked || out.attestation.eligible || out.waitForConfirmations;
    if (!stillLinked && linked) {
      if (!this.vouchStore.tryRecord({ address, takerKey, limit, nowSec })) throw new RelayError("ADDRESS_VOUCH_LIMIT", 429);
    }
    if (!linked) return { ...out, linked: false };
    // A fresh link token on every signature: the app keeps it and shows it
    // to renew or unlink, so nobody else can remove this link. Each device
    // that signs gets its own token; the link keeps the newest few, so a
    // new device does not cancel the others. One address
    // links at most maxLinkedWalletsPerAddress wallets at once; the oldest
    // links make way for this one.
    const linkToken = randomBytes(16).toString("hex");
    this.vouchStore.addLink({ address, takerKey, nowSec, token: linkToken });
    // A device that signs again sends the token it had, so its old one does
    // not keep a place another device could use.
    if (typeof previousLinkToken === "string" && previousLinkToken.length <= 64) {
      this.vouchStore.dropToken({ address, takerKey, token: previousLinkToken });
    }
    // Lets the same wallet, restored from its recovery phrase on another
    // device, get this link back without a new AU signature.
    if (validRestore(restoreId, restoreBox)) this.vouchStore.putRestore({ address, takerKey, restoreId, box: restoreBox, nowSec });
    const replaced = this.vouchStore.trimLinks({ address, keep: this.opt.maxLinkedWalletsPerAddress });
    return { ...out, linked: true, linkToken, ...(replaced ? { replacedLinks: replaced } : {}) };
  }

  /**
   * A fresh attestation for a pair that signed before, with no new
   * signature. The balance is checked again each time. The attestation is
   * bound to takerKey, so it helps nobody but that taker.
   * @param {object} req address, takerKey, linkToken and optional outpoints.
   *   A link made before link tokens existed renews without one and gets one.
   * @returns {Promise<object>} Same shape as attest(), with linked true (and
   *   linkToken when a new one was issued).
   * @throws {RelayError} BAD_TAKER_KEY, BAD_ADDRESS, ADDRESS_RATE_LIMITED,
   *   NOT_LINKED (404, also for a wrong token), balance errors or node errors.
   */
  async renew({ address, takerKey, linkToken = null, outpoints = null, restoreId = null, restoreBox = null }) {
    const nowSec = this.now();
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    const tokenState = this.vouchStore.checkToken({ address, takerKey: tk, token: linkToken });
    if (tokenState === "not_linked" || tokenState === "bad_token") throw new RelayError("NOT_LINKED", 404);
    // Counted per link, and only with the link's token, so a request
    // without it cannot use up the link's renewals.
    this.#limitAddress("link", `${address}|${tk}`);
    const bal = await this.#balance({ address, outpoints, budget: "renew" });
    if (!bal.ok) throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    // Look again: while this request waited for the node, a new signature
    // may have replaced this link, or another renew may have given it a
    // token. Never bring back a replaced link.
    const nowState = this.vouchStore.checkToken({ address, takerKey: tk, token: linkToken });
    if (nowState === "not_linked") throw new RelayError("NOT_LINKED", 404);
    const out = { ...this.#issue({ address, takerKey: tk, bal, nowSec }), linked: true };
    if (nowState === "no_token") {
      out.linkToken = randomBytes(16).toString("hex");
      this.vouchStore.addLink({ address, takerKey: tk, nowSec, token: out.linkToken });
    }
    // A device that holds the link registers the restore entry, also for a
    // link made before restore entries existed.
    if (validRestore(restoreId, restoreBox)) out.restoreSaved = this.vouchStore.putRestore({ address, takerKey: tk, restoreId, box: restoreBox, nowSec });
    return out;
  }

  /**
   * Gives a device of a restored wallet its links back: for each link of
   * takerKey whose restore entry has this restoreId, a new device token
   * and the box the app encrypted. No balance check here; the app renews
   * next, which checks the balance as always. Nothing about the AU address
   * is learnt or returned in the clear.
   * @param {object} req takerKey and restoreId.
   * @returns {{links: {box: string, linkToken: string}[]}} Empty when
   *   nothing matches (also for a wrong restore id).
   * @throws {RelayError} BAD_TAKER_KEY, BAD_RESTORE_ID or ADDRESS_RATE_LIMITED.
   */
  restore({ takerKey, restoreId }) {
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof restoreId !== "string" || !RESTORE_ID.test(restoreId)) throw new RelayError("BAD_RESTORE_ID");
    // Counted with the per-address limit, per taker key.
    if (!this.addressLimiter.allow(`restore:${tk}`, this.now() * 1000)) throw new RelayError("ADDRESS_RATE_LIMITED", 429);
    const found = this.vouchStore.restoreLinks({ takerKey: tk, restoreId, newToken: () => randomBytes(16).toString("hex"), nowSec: this.now() });
    return { links: found.map((f) => ({ box: f.box, linkToken: f.token })) };
  }

  /**
   * The address's AU, for a wallet screen. Read only: no attestation, no
   * link, no signature. Same rules as the discount (6 confirmations, mined
   * coins 100, confirmed chain only), the same limits and the same cache.
   * @param {object} req address and optional outpoints.
   * @returns {Promise<object>} address, confirmed_au, waiting_au (decimal
   *   strings), meets_minimum, minimum_au and check details.
   * @throws {RelayError} BAD_ADDRESS, ADDRESS_RATE_LIMITED, balance or node errors.
   */
  async balance({ address, outpoints = null }) {
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    // Its own count per address: anyone may ask, so it never shares a
    // count with the holder's own requests.
    this.#limitAddress("balance", address);
    const bal = await this.#balance({ address, outpoints });
    if (!bal.ok) throw new RelayError(bal.reason, errorKind(bal.reason) === "service_unavailable" ? 503 : 400);
    // Formats base units as an AU decimal string without trailing zeros.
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
   * Removes a link, for every device of it. It needs a link token one of
   * those devices got when it signed, so nobody else can remove it (a link made before tokens existed needs
   * none). It does not free a slot in the daily limit.
   * @param {object} req address, takerKey and linkToken.
   * @returns {{unlinked: boolean}} False when there was no such link or the
   *   token does not match.
   * @throws {RelayError} BAD_TAKER_KEY, BAD_ADDRESS or ADDRESS_RATE_LIMITED.
   */
  unlink({ address, takerKey, linkToken = null }) {
    let tk;
    try { tk = normalizeTakerKey(takerKey); } catch { throw new RelayError("BAD_TAKER_KEY"); }
    if (typeof address !== "string" || !/^[1-9A-HJ-NP-Za-km-z]{25,40}$/.test(address)) throw new RelayError("BAD_ADDRESS");
    const tokenState = this.vouchStore.checkToken({ address, takerKey: tk, token: linkToken });
    if (tokenState !== "ok" && tokenState !== "no_token") return { unlinked: false };
    this.#limitAddress("link", `${address}|${tk}`);
    return { unlinked: this.vouchStore.removeLink({ address, takerKey: tk }) };
  }

  /**
   * Signs the attestation for a finished balance check. eligible is true when
   * mature AU reaches minAu; the attestation carries only the address's hash.
   * @param {object} req address, takerKey, bal (checkAuBalance result) and nowSec.
   * @returns {object} attestation, counted, waitForConfirmations, result
   *   (eligible, waiting_for_confirmations or not_eligible) and check.
   */
  #issue({ address, takerKey, bal, nowSec }) {
    const eligible = bal.matureBaseUnits >= this.minBaseUnits;
    const attestation = signAttestation(
      { takerKey, auRef: auRefFor(address, this.auRefKey), eligible, issuedAt: nowSec, expiresAt: nowSec + this.opt.attestationTtlSec },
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
