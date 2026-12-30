// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The text an AU holder signs with their AU wallet's "Sign message"
// (signmessage). It names AuTrade, AU mainnet, the address, the taker's
// swap key and an expiry, so a signature cannot be reused for anything else.
import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { normalizeTakerKey } from "./attestation.js";

export const CHALLENGE_PREFIX = "AuTrade.io fee discount proof v1";
export const CHALLENGE_NETWORK = "AU mainnet";
const ADDRESS_RE = /^[1-9A-HJ-NP-Za-km-z]{25,40}$/; // base58, P2PKH-sized

/**
 * Builds the one-line text an AU holder signs. The fields are joined with
 * " | " in a fixed order, so parseChallengeText can rebuild it exactly.
 * @param {object} f address, takerKey, nonce, issuedAt and expiresAt.
 * @returns {string} Challenge text.
 */
export function buildChallengeText({ address, takerKey, nonce, issuedAt, expiresAt }) {
  return [
    CHALLENGE_PREFIX,
    `network=${CHALLENGE_NETWORK}`,
    `address=${address}`,
    `takerKey=${takerKey}`,
    `nonce=${nonce}`,
    `issuedAt=${issuedAt}`,
    `expiresAt=${expiresAt}`
  ].join(" | ");
}

/**
 * Strict parser. Returns { ok, reason, fields }.
 * Checks prefix, network, address shape, lower-case taker key, 32-hex nonce,
 * whole-second times with expiresAt after issuedAt, and that rebuilding the text
 * gives the same string (so no field can be added, dropped or reordered).
 * @param {string} text Signed challenge text, at most 400 characters.
 * @returns {{ok: boolean, reason?: string, fields?: object}} Never throws.
 */
export function parseChallengeText(text) {
  /** A failed parse with its reason. */
  const fail = (reason) => ({ ok: false, reason });
  if (typeof text !== "string" || text.length > 400) return fail("MALFORMED_CHALLENGE");
  const parts = text.split(" | ");
  if (parts[0] !== CHALLENGE_PREFIX) return fail("CHALLENGE_NOT_FOR_AUTRADE");
  const want = ["network", "address", "takerKey", "nonce", "issuedAt", "expiresAt"];
  const fields = {};
  for (const p of parts.slice(1)) {
    const i = p.indexOf("=");
    if (i <= 0) return fail("MALFORMED_CHALLENGE");
    const k = p.slice(0, i);
    if (!want.includes(k) || k in fields) return fail("MALFORMED_CHALLENGE");
    fields[k] = p.slice(i + 1);
  }
  if (fields.network !== CHALLENGE_NETWORK) return fail("CHALLENGE_NOT_AU_MAINNET");
  if (!fields.address || !ADDRESS_RE.test(fields.address)) return fail("CHALLENGE_BAD_ADDRESS");
  try {
    if (normalizeTakerKey(fields.takerKey) !== fields.takerKey) return fail("CHALLENGE_BAD_TAKER_KEY");
  } catch {
    return fail("CHALLENGE_MISSING_TAKER_KEY");
  }
  if (!/^[0-9a-f]{32}$/.test(fields.nonce || "")) return fail("CHALLENGE_BAD_NONCE");
  for (const k of ["issuedAt", "expiresAt"]) {
    if (!/^\d{1,12}$/.test(fields[k] || "")) return fail("CHALLENGE_MISSING_EXPIRY");
    fields[k] = Number(fields[k]);
  }
  if (fields.expiresAt <= fields.issuedAt) return fail("CHALLENGE_BAD_EXPIRY");
  if (buildChallengeText(fields) !== text) return fail("MALFORMED_CHALLENGE");
  return { ok: true, fields };
}

/** Longest challenge id accepted (an issued id is about 400 characters). */
const MAX_ID_LENGTH = 1024;

/** base64url text of a Buffer or string. */
const b64u = (v) => Buffer.from(v).toString("base64url");

/**
 * Single-use challenges that the relay does not keep while they are open.
 *
 * The challenge id carries the challenge text itself and an HMAC-SHA256 of
 * it, made with a key only the relay knows. So issuing a challenge stores
 * nothing, and no number of open challenges can fill the relay or make it
 * answer BUSY. A challenge is marked as used only after its signature was
 * checked, so only someone who holds an AU address's key can add to that
 * list. The list keeps a used challenge until it expires; if it ever grows
 * past maxUsed, the oldest entries make way (a challenge's signature is seen
 * only by its signer and the relay, so this costs nothing in practice).
 */
export class ChallengeStore {
  /**
   * @param {object} [opts] ttlSec: challenge lifetime (default 300 s);
   *   secret: HMAC key (Buffer, at least 32 bytes; default a random key, so
   *   challenges then end with a restart); maxUsed: most used challenges kept
   *   (default 100000).
   */
  constructor({ ttlSec = 300, secret = null, maxUsed = 100000 } = {}) {
    this.ttlSec = ttlSec;
    this.maxUsed = maxUsed;
    this.secret = secret && secret.length >= 32 ? Buffer.from(secret) : randomBytes(32);
    this.used = new Map(); // nonce -> expiresAt, oldest first
  }

  /**
   * The HMAC of a challenge text.
   * @param {string} text Challenge text.
   * @returns {Buffer} 32 bytes.
   */
  #mac(text) {
    return createHmac("sha256", this.secret).update("autrade-challenge-v1\0").update(text).digest();
  }

  /**
   * Creates a new challenge with a random nonce. Stores nothing.
   * @param {object} req address, takerKey and nowSec (unix seconds).
   * @returns {{challengeId: string, message: string, expiresAt: number}}
   * @throws {Error} A plain Error when takerKey is not a valid compressed public key.
   */
  issue({ address, takerKey, nowSec }) {
    const nonce = randomBytes(16).toString("hex");
    const issuedAt = nowSec;
    const expiresAt = nowSec + this.ttlSec;
    const text = buildChallengeText({ address, takerKey: normalizeTakerKey(takerKey), nonce, issuedAt, expiresAt });
    return { challengeId: `${b64u(text)}.${b64u(this.#mac(text))}`, message: text, expiresAt };
  }

  /**
   * Checks a challenge id without using it up: its HMAC, its text, that it
   * has not expired and that it was not used.
   * @param {string} id Challenge id from issue().
   * @param {number} nowSec Current unix time.
   * @returns {{ok: boolean, reason?: string, rec?: object}} rec holds text,
   *   address, nonce and expiresAt. reason is UNKNOWN_OR_USED_CHALLENGE or
   *   CHALLENGE_EXPIRED.
   */
  check(id, nowSec) {
    const unknown = { ok: false, reason: "UNKNOWN_OR_USED_CHALLENGE" };
    if (typeof id !== "string" || id.length > MAX_ID_LENGTH) return unknown;
    const parts = id.split(".");
    if (parts.length !== 2 || !/^[A-Za-z0-9_-]+$/.test(parts[0]) || !/^[A-Za-z0-9_-]{43}$/.test(parts[1])) return unknown;
    const text = Buffer.from(parts[0], "base64url").toString("utf8");
    const given = Buffer.from(parts[1], "base64url");
    const want = this.#mac(text);
    if (given.length !== want.length || !timingSafeEqual(given, want)) return unknown;
    // Only the relay can make a valid HMAC, so the text is the relay's own;
    // parse it anyway so a key change can never let a strange text through.
    const parsed = parseChallengeText(text);
    if (!parsed.ok) return unknown;
    const { address, nonce, expiresAt } = parsed.fields;
    if (nowSec >= expiresAt) return { ok: false, reason: "CHALLENGE_EXPIRED" };
    if (this.used.has(nonce)) return unknown;
    return { ok: true, rec: { id, text, address, nonce, expiresAt } };
  }

  /**
   * Marks a checked challenge as used. Call it once its signature is good.
   * @param {object} rec From check().
   * @param {number} nowSec Current unix time.
   * @returns {boolean} False when it was used meanwhile (two requests at once).
   */
  claim(rec, nowSec) {
    if (this.used.has(rec.nonce)) return false;
    // Drop expired entries from the oldest end; a full pass only when full.
    for (const [nonce, exp] of this.used) { if (nowSec < exp) break; this.used.delete(nonce); }
    if (this.used.size >= this.maxUsed) this.sweep(nowSec);
    while (this.used.size >= this.maxUsed) this.used.delete(this.used.keys().next().value);
    this.used.set(rec.nonce, rec.expiresAt);
    return true;
  }

  /**
   * Makes a claimed challenge usable again, when the node could not answer,
   * so its holder can retry without signing again.
   * @param {object} rec From check().
   */
  release(rec) {
    this.used.delete(rec.nonce);
  }

  /**
   * check() and claim() in one step.
   * @param {string} id Challenge id from issue().
   * @param {number} nowSec Current unix time.
   * @returns {{ok: boolean, reason?: string, rec?: object}}
   */
  take(id, nowSec) {
    const r = this.check(id, nowSec);
    if (!r.ok) return r;
    if (!this.claim(r.rec, nowSec)) return { ok: false, reason: "UNKNOWN_OR_USED_CHALLENGE" };
    return r;
  }

  /** @returns {number} Used challenges the store still keeps (open ones are never kept). */
  storedCount() {
    return this.used.size;
  }

  /**
   * Drops used challenges that have expired.
   * @param {number} nowSec Current unix time.
   */
  sweep(nowSec) {
    for (const [nonce, exp] of this.used) if (nowSec >= exp) this.used.delete(nonce);
  }
}
