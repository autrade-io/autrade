// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks a Bitcoin-style signed message ("Sign message" in the AurumCoin
// wallet, `signmessage` in its console) without asking the AU node.
//
// AurumCoin wallets disagree on the text they put in front of the message:
// the 0.12 wallets use "Aurumcoin Signed Message:\n" and the v32 wallets
// (Bitcoin Core based) use "Bitcoin Signed Message:\n". A node accepts only
// its own, so a signature from the other kind of wallet would fail
// verifymessage. This check accepts both. The relay still asks its node
// when this check says no, so nothing the node accepts is lost.
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { ripemd160 } from "@noble/hashes/legacy.js";
import { bytesToHex, concatBytes } from "@noble/hashes/utils.js";

export const MESSAGE_MAGICS = Object.freeze(["Bitcoin Signed Message:\n", "Aurumcoin Signed Message:\n"]);
// AU mainnet P2PKH version byte (addresses start with "1"), from
// src/kernel/chainparams.cpp in github.com/aurumcoin-au/Aurumcoin-AU.
export const AU_P2PKH_VERSION = 0x00;

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
/** Double SHA-256, as Bitcoin uses for checksums and message hashes. */
const sha256d = (b) => sha256(sha256(b));

/**
 * Encodes bytes as base58check (payload plus a 4-byte double-SHA-256 checksum).
 * @param {Uint8Array} payload Version byte and data.
 * @returns {string} Base58 text.
 */
export function base58check(payload) {
  const full = concatBytes(payload, sha256d(payload).slice(0, 4));
  let n = BigInt("0x" + bytesToHex(full));
  let out = "";
  while (n > 0n) { out = ALPHABET[Number(n % 58n)] + out; n /= 58n; }
  for (const b of full) { if (b === 0) out = "1" + out; else break; }
  return out;
}

/**
 * Decodes a base58check string; returns null when it is not valid.
 * @param {string} str Base58 text, at most 64 characters.
 * @returns {Uint8Array|null} Payload without the checksum.
 */
export function base58checkDecode(str) {
  if (typeof str !== "string" || str.length === 0 || str.length > 64) return null;
  let n = 0n;
  for (const c of str) {
    const i = ALPHABET.indexOf(c);
    if (i < 0) return null;
    n = n * 58n + BigInt(i);
  }
  let hex = n === 0n ? "" : n.toString(16);
  if (hex.length % 2) hex = "0" + hex;
  const body = hex.match(/../g)?.map((h) => parseInt(h, 16)) ?? [];
  let zeros = 0;
  for (const c of str) { if (c === "1") zeros++; else break; }
  const full = Uint8Array.from([...new Array(zeros).fill(0), ...body]);
  if (full.length < 5) return null;
  const payload = full.slice(0, -4);
  const check = sha256d(payload).slice(0, 4);
  for (let i = 0; i < 4; i++) if (check[i] !== full[full.length - 4 + i]) return null;
  return payload;
}

/**
 * True for an AU mainnet P2PKH address (version 0, 20-byte hash).
 * @param {string} address Candidate address.
 * @param {number} [version] Version byte (default 0, AU mainnet).
 * @returns {boolean}
 */
export function isAuP2pkhAddress(address, version = AU_P2PKH_VERSION) {
  const p = base58checkDecode(address);
  return Boolean(p && p.length === 21 && p[0] === version);
}

/**
 * Bitcoin compact-size length prefix for message signing.
 * @param {number} n Length in bytes (handles values up to 65535).
 * @returns {Uint8Array}
 */
function varint(n) {
  if (n < 0xfd) return Uint8Array.of(n);
  return Uint8Array.of(0xfd, n & 0xff, n >> 8);
}

/**
 * Hash that "Sign message" signs: double SHA-256 of the length-prefixed magic
 * text followed by the length-prefixed message.
 * @param {string} message Signed text.
 * @param {string} magic Prefix such as "Bitcoin Signed Message:\n".
 * @returns {Uint8Array} 32-byte hash.
 */
export function messageHash(message, magic) {
  const enc = new TextEncoder();
  const m = enc.encode(magic);
  const t = enc.encode(message);
  return sha256d(concatBytes(varint(m.length), m, varint(t.length), t));
}

/**
 * Builds a P2PKH address from a public key.
 * @param {Uint8Array} pubkey Compressed or uncompressed public key.
 * @param {number} [version] Version byte (default 0, AU mainnet).
 * @returns {string} Base58check address.
 */
export function p2pkhAddress(pubkey, version = AU_P2PKH_VERSION) {
  return base58check(concatBytes(Uint8Array.of(version), ripemd160(sha256(pubkey))));
}

/**
 * True when signatureB64 signs message for address under any of the magics.
 * Never throws: a malformed signature is simply not valid.
 * @param {string} address AU address that should have signed.
 * @param {string} signatureB64 65-byte compact signature in base64.
 * @param {string} message Signed text.
 * @param {object} [opts] version (address version byte) and magics (prefixes to try).
 * @returns {boolean}
 * Runs fully offline; the node is not asked.
 */
export function verifySignedMessage(address, signatureB64, message, { version = AU_P2PKH_VERSION, magics = MESSAGE_MAGICS } = {}) {
  if (typeof signatureB64 !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(signatureB64.trim())) return false;
  const raw = Buffer.from(signatureB64.trim(), "base64");
  if (raw.length !== 65) return false;
  const header = raw[0] - 27;
  if (header < 0 || header > 7) return false;
  const recid = header & 3;
  const compressed = header >= 4;
  const sig = new Uint8Array(65);
  sig[0] = recid;
  sig.set(raw.subarray(1), 1);
  for (const magic of magics) {
    try {
      const pub = secp256k1.recoverPublicKey(sig, messageHash(String(message), magic), { prehash: false });
      const pt = secp256k1.Point.fromBytes(pub);
      if (p2pkhAddress(pt.toBytes(compressed), version) === address) return true;
    } catch {
      // try the next magic
    }
  }
  return false;
}
