// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// AuTrade discount attestation: build, sign and verify.
//
// Format (also documented on /fees/#attestation):
//   { v, kid, takerKey, auRef, eligible, issuedAt, expiresAt, sig }
// Signature: ES256K, secp256k1 ECDSA over SHA-256 of the canonical bytes,
// 64-byte compact r||s with low S, hex encoded.
// Canonical bytes: "AUTRADE_ATTESTATION_V1\n" followed by the JSON of the
// other seven fields in exactly this order, with no spaces.
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { bytesToHex, concatBytes, hexToBytes } from "@noble/hashes/utils.js";
import { hmac } from "@noble/hashes/hmac.js";

export const ATTESTATION_VERSION = 1;
export const ATTESTATION_DOMAIN = "AUTRADE_ATTESTATION_V1\n";
export const ALG = "ES256K";
const FIELDS = ["v", "kid", "takerKey", "auRef", "eligible", "issuedAt", "expiresAt"];
const ALL_FIELDS = new Set([...FIELDS, "sig"]);
const HEX_RE = /^[0-9a-f]+$/;

/**
 * Checks that a value is a compressed secp256k1 public key in hex.
 * @param {unknown} hex Candidate key (66 hex characters, prefix 02 or 03).
 * @returns {boolean} True only when the string has the right shape and decodes
 *   to a point on the curve. Never throws.
 */
export function isCompressedPubkeyHex(hex) {
  if (typeof hex !== "string" || hex.length !== 66 || !/^0[23][0-9a-fA-F]{64}$/.test(hex)) return false;
  try {
    secp256k1.Point.fromHex(hex.toLowerCase());
    return true;
  } catch {
    return false;
  }
}

/**
 * Validates a taker public key and returns it in lower case.
 * @param {string} hex Compressed secp256k1 public key in hex.
 * @returns {string} The same key in lower-case hex.
 * @throws {Error} When the key is not a valid compressed public key.
 */
export function normalizeTakerKey(hex) {
  if (!isCompressedPubkeyHex(hex)) throw new Error("takerKey must be a compressed secp256k1 public key (66 hex characters).");
  return hex.toLowerCase();
}

/**
 * The reference to the AU address that an attestation carries, not the
 * address itself. With a key (the relay passes one derived from its secret
 * key) it is HMAC-SHA256, so a maker who sees it cannot find the address by
 * hashing a list of known AU addresses. Without a key: plain sha256 (tests).
 * @param {string} address AU address (any value is turned into a string).
 * @param {Uint8Array|null} [key] HMAC key.
 * @returns {string} 64 lower-case hex characters.
 */
export function auRefFor(address, key = null) {
  const data = new TextEncoder().encode(String(address));
  return bytesToHex(key ? hmac(sha256, key, concatBytes(new TextEncoder().encode("autrade-auref\n"), data)) : sha256(data));
}

/**
 * The key auRefFor uses for this relay: sha256 of a fixed label and the
 * relay's secret key, so it stays the same across restarts.
 * @param {string} secretKeyHex The relay's 32-byte secret key, hex.
 * @returns {Uint8Array}
 */
export function auRefKeyFor(secretKeyHex) {
  return sha256(concatBytes(new TextEncoder().encode("autrade-auref-key\n"), hexToBytes(secretKeyHex)));
}

/**
 * Builds the exact bytes that are signed and verified: the domain line
 * followed by the JSON of the seven signed fields in fixed order. Extra
 * fields on the input (such as sig) are ignored.
 * @param {object} att Attestation or its unsigned fields.
 * @returns {Uint8Array} UTF-8 bytes of the canonical message.
 */
export function canonicalBytes(att) {
  const ordered = {};
  for (const f of FIELDS) ordered[f] = att[f];
  return new TextEncoder().encode(ATTESTATION_DOMAIN + JSON.stringify(ordered));
}

/**
 * Derives the compressed public key for a relay signing key.
 * @param {string} secretKeyHex 32-byte secret key in hex.
 * @returns {string} Compressed public key, 66 hex characters.
 * @throws {Error} When the secret key is not valid hex or not a valid scalar.
 */
export function publicKeyHexFromSecret(secretKeyHex) {
  return bytesToHex(secp256k1.getPublicKey(hexToBytes(secretKeyHex), true));
}

/**
 * Builds and signs an attestation with the relay key (ES256K, compact low-S).
 * @param {object} fields Unsigned fields: takerKey, auRef, eligible,
 *   issuedAt and expiresAt (unix seconds). eligible counts as true only when it
 *   is exactly true.
 * @param {{kid: string, secretKeyHex: string}} signer Key id and secret key.
 * @returns {object} The attestation with all signed fields plus sig (hex).
 * @throws {Error} When takerKey is invalid, auRef is not 64 lower-case hex, or
 *   the times are not integers with expiresAt after issuedAt.
 * Security: the AU address is never part of the attestation, only its hash.
 */
export function signAttestation(fields, { kid, secretKeyHex }) {
  const att = {
    v: ATTESTATION_VERSION,
    kid: String(kid),
    takerKey: normalizeTakerKey(fields.takerKey),
    auRef: String(fields.auRef),
    eligible: fields.eligible === true,
    issuedAt: fields.issuedAt,
    expiresAt: fields.expiresAt
  };
  if (!/^[0-9a-f]{64}$/.test(att.auRef)) throw new Error("auRef must be 64 lower-case hex characters.");
  if (!Number.isSafeInteger(att.issuedAt) || !Number.isSafeInteger(att.expiresAt) || att.expiresAt <= att.issuedAt) {
    throw new Error("issuedAt and expiresAt must be unix seconds with expiresAt after issuedAt.");
  }
  // noble signs SHA-256(message) by default (prehash) and returns compact, low-S.
  const sig = secp256k1.sign(canonicalBytes(att), hexToBytes(secretKeyHex));
  return { ...att, sig: bytesToHex(sig) };
}

/**
 * Verifies an attestation for one taker.
 * keys: array in the relay-keys.json format ({kid, alg, public_key, valid_from, valid_until}).
 * Returns { ok, reason, eligible, discount }. discount is true only when the
 * attestation is valid AND eligible. Anything else means the taker pays the
 * standard rate.
 * @param {object} att Attestation received from the relay or the taker.
 * @param {object} opts keys, takerKey (the taker the swap is with), nowSec
 *   (current unix time), maxTtlSec (longest allowed lifetime, default 900)
 *   and clockSkewSec (allowed issue time in the future, default 60).
 * @returns {{ok: boolean, reason: string, eligible: boolean, discount: boolean}}
 *   reason is "OK" or a fixed error code such as EXPIRED or BAD_SIGNATURE.
 * Never throws: every failure comes back as ok false.
 */
export function verifyAttestation(att, { keys, takerKey, nowSec, maxTtlSec = 900, clockSkewSec = 60 }) {
  /** A failed check with its reason; never a discount. */
  const fail = (reason) => ({ ok: false, reason, eligible: false, discount: false });
  if (!att || typeof att !== "object" || Array.isArray(att)) return fail("MALFORMED");
  for (const k of Object.keys(att)) if (!ALL_FIELDS.has(k)) return fail("UNKNOWN_FIELD");
  if (att.v !== ATTESTATION_VERSION) return fail("UNSUPPORTED_VERSION");
  if (typeof att.kid !== "string" || !att.kid) return fail("MALFORMED");
  if (typeof att.takerKey !== "string" || !isCompressedPubkeyHex(att.takerKey)) return fail("MALFORMED");
  if (typeof att.auRef !== "string" || !/^[0-9a-f]{64}$/.test(att.auRef)) return fail("MALFORMED");
  if (typeof att.eligible !== "boolean") return fail("MALFORMED");
  if (!Number.isSafeInteger(att.issuedAt) || !Number.isSafeInteger(att.expiresAt)) return fail("MALFORMED");
  if (typeof att.sig !== "string" || att.sig.length !== 128 || !HEX_RE.test(att.sig)) return fail("MALFORMED");
  if (!Number.isSafeInteger(nowSec)) return fail("BAD_CLOCK");

  let expectedTaker;
  try {
    expectedTaker = normalizeTakerKey(takerKey);
  } catch {
    return fail("BAD_EXPECTED_TAKER_KEY");
  }
  if (att.takerKey.toLowerCase() !== expectedTaker) return fail("TAKER_KEY_MISMATCH");

  const key = (keys || []).find((k) => k && k.kid === att.kid);
  if (!key) return fail("UNKNOWN_KID");
  if (key.alg !== ALG) return fail("UNSUPPORTED_ALG");
  if (Number.isSafeInteger(key.valid_from) && att.issuedAt < key.valid_from) return fail("KEY_NOT_VALID_YET");
  if (Number.isSafeInteger(key.valid_until) && att.issuedAt > key.valid_until) return fail("KEY_RETIRED");

  if (att.expiresAt <= att.issuedAt) return fail("BAD_LIFETIME");
  if (att.expiresAt - att.issuedAt > maxTtlSec) return fail("LIFETIME_TOO_LONG");
  if (att.issuedAt > nowSec + clockSkewSec) return fail("ISSUED_IN_FUTURE");
  if (nowSec >= att.expiresAt) return fail("EXPIRED");

  let valid = false;
  try {
    valid = secp256k1.verify(hexToBytes(att.sig), canonicalBytes(att), hexToBytes(key.public_key));
  } catch {
    valid = false;
  }
  if (!valid) return fail("BAD_SIGNATURE");
  return { ok: true, reason: "OK", eligible: att.eligible, discount: att.eligible === true };
}
