// The text an AU holder signs with their AU wallet's "Sign message"
// (signmessage). It names AuTrade, AU mainnet, the address, the taker's
// swap key and an expiry, so a signature cannot be reused for anything else.
import { randomBytes } from "node:crypto";
import { normalizeTakerKey } from "./attestation.js";

export const CHALLENGE_PREFIX = "AuTrade.io fee discount proof v1";
export const CHALLENGE_NETWORK = "AU mainnet";
const ADDRESS_RE = /^[1-9A-HJ-NP-Za-km-z]{25,40}$/; // base58, P2PKH-sized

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

/** Strict parser. Returns { ok, reason, fields }. */
export function parseChallengeText(text) {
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

/**
 * In-memory, single-use challenge store. A challenge can be redeemed once,
 * and only before it expires. Restarting the relay forgets all challenges,
 * which is safe: users just ask for a new one.
 */
export class ChallengeStore {
  constructor({ ttlSec = 300, maxOpen = 10000 } = {}) {
    this.ttlSec = ttlSec;
    this.maxOpen = maxOpen;
    this.open = new Map();
  }

  issue({ address, takerKey, nowSec }) {
    this.sweep(nowSec);
    if (this.open.size >= this.maxOpen) throw Object.assign(new Error("Too many open challenges."), { code: "BUSY" });
    const id = randomBytes(16).toString("hex");
    const nonce = randomBytes(16).toString("hex");
    const issuedAt = nowSec;
    const expiresAt = nowSec + this.ttlSec;
    const text = buildChallengeText({ address, takerKey: normalizeTakerKey(takerKey), nonce, issuedAt, expiresAt });
    this.open.set(id, { id, text, address, expiresAt });
    return { challengeId: id, message: text, expiresAt };
  }

  /** Removes the challenge and returns it, or a reason. One try per challenge. */
  take(id, nowSec) {
    const rec = typeof id === "string" ? this.open.get(id) : undefined;
    if (!rec) return { ok: false, reason: "UNKNOWN_OR_USED_CHALLENGE" };
    this.open.delete(id);
    if (nowSec >= rec.expiresAt) return { ok: false, reason: "CHALLENGE_EXPIRED" };
    return { ok: true, rec };
  }

  sweep(nowSec) {
    for (const [id, rec] of this.open) if (nowSec >= rec.expiresAt) this.open.delete(id);
  }
}
