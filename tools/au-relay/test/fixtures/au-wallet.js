// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// TEST ONLY: a tiny AU-style wallet that signs messages the way Bitcoin-family
// wallets do (signmessage: compact recoverable secp256k1 signature, base64).
// The address version byte (0x17) is a placeholder for the mock, not AU
// mainnet's 0. So the relay's own offline check (src/message-sig.js, which
// expects version 0) does not match these addresses, and the relay falls
// back to the mock node's verifymessage, which also uses real crypto. Tests
// of the offline check itself build version-0 addresses.
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { ripemd160 } from "@noble/hashes/legacy.js";
import { bytesToHex, concatBytes } from "@noble/hashes/utils.js";

export const MOCK_MESSAGE_MAGIC = "Aurumcoin Signed Message:\n"; // assumption, mock only
export const MOCK_P2PKH_VERSION = 0x17; // assumption, mock only

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
/** Double SHA-256. */
const sha256d = (b) => sha256(sha256(b));

/**
 * Base58check encoding (payload plus 4-byte checksum).
 * @param {Uint8Array} payload
 * @returns {string}
 */
export function base58check(payload) {
  const full = concatBytes(payload, sha256d(payload).slice(0, 4));
  let n = BigInt("0x" + bytesToHex(full));
  let out = "";
  while (n > 0n) { out = ALPHABET[Number(n % 58n)] + out; n /= 58n; }
  for (const b of full) { if (b === 0) out = "1" + out; else break; }
  return out;
}

/** Compact-size length prefix (lengths up to 65535). */
function varint(n) {
  if (n < 0xfd) return Uint8Array.of(n);
  return Uint8Array.of(0xfd, n & 0xff, n >> 8);
}

/**
 * Hash that signmessage signs.
 * @param {string} message
 * @param {string} [magic] Prefix (default the mock magic).
 * @returns {Uint8Array} 32 bytes.
 */
export function messageHash(message, magic = MOCK_MESSAGE_MAGIC) {
  const enc = new TextEncoder();
  const m = enc.encode(magic);
  const t = enc.encode(message);
  return sha256d(concatBytes(varint(m.length), m, varint(t.length), t));
}

/**
 * P2PKH address for a public key.
 * @param {Uint8Array} pubkeyCompressed
 * @param {number} [version] Version byte (default the mock version 0x17).
 * @returns {string}
 */
export function p2pkhAddress(pubkeyCompressed, version = MOCK_P2PKH_VERSION) {
  return base58check(concatBytes(Uint8Array.of(version), ripemd160(sha256(pubkeyCompressed))));
}

/**
 * TEST ONLY. A wallet with a random key that can sign messages.
 * @param {number} [version] Address version byte.
 * @returns {{address: string, pubkeyHex: string, signMessage: function(string): string}}
 */
export function makeWallet(version = MOCK_P2PKH_VERSION) {
  const sk = secp256k1.utils.randomSecretKey();
  const pk = secp256k1.getPublicKey(sk, true);
  return {
    address: p2pkhAddress(pk, version),
    pubkeyHex: bytesToHex(pk),
    /** Signs a message; returns a 65-byte compact signature in base64. */
    signMessage(message) {
      const rec = secp256k1.sign(messageHash(message), sk, { prehash: false, format: "recovered" });
      const out = new Uint8Array(65);
      out[0] = 27 + rec[0] + 4; // compressed key
      out.set(rec.slice(1), 1);
      return Buffer.from(out).toString("base64");
    }
  };
}

/**
 * Same check a Bitcoin-family node does in verifymessage.
 * @param {string} address
 * @param {string} signatureB64
 * @param {string} message
 * @param {number} [version]
 * @returns {boolean}
 * @throws {Error} When the signature is not 65 bytes ("Malformed base64 encoding").
 */
export function verifyMessage(address, signatureB64, message, version = MOCK_P2PKH_VERSION) {
  const raw = Buffer.from(signatureB64, "base64");
  if (raw.length !== 65) throw new Error("Malformed base64 encoding");
  const header = raw[0] - 27;
  if (header < 0 || header > 7) return false;
  const recid = header & 3;
  const compressed = header >= 4;
  const sig = new Uint8Array(65);
  sig[0] = recid;
  sig.set(raw.subarray(1), 1);
  let pub;
  try {
    pub = secp256k1.recoverPublicKey(sig, messageHash(message), { prehash: false });
  } catch {
    return false;
  }
  const pt = secp256k1.Point.fromBytes(pub);
  return p2pkhAddress(pt.toBytes(compressed), version) === address;
}

/**
 * A random valid compressed secp256k1 key, for use as a takerKey.
 * @returns {string} 66 hex characters.
 */
export function randomTakerKey() {
  return bytesToHex(secp256k1.getPublicKey(secp256k1.utils.randomSecretKey(), true));
}
