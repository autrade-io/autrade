// TEST ONLY: a tiny AU-style wallet that signs messages the way Bitcoin-family
// wallets do (signmessage: compact recoverable secp256k1 signature, base64).
// The magic string and address version byte are placeholders for the mock;
// the real relay never needs them, because the real AU node checks signatures.
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { ripemd160 } from "@noble/hashes/legacy.js";
import { bytesToHex, concatBytes } from "@noble/hashes/utils.js";

export const MOCK_MESSAGE_MAGIC = "Aurumcoin Signed Message:\n"; // assumption, mock only
export const MOCK_P2PKH_VERSION = 0x17; // assumption, mock only

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
const sha256d = (b) => sha256(sha256(b));

export function base58check(payload) {
  const full = concatBytes(payload, sha256d(payload).slice(0, 4));
  let n = BigInt("0x" + bytesToHex(full));
  let out = "";
  while (n > 0n) { out = ALPHABET[Number(n % 58n)] + out; n /= 58n; }
  for (const b of full) { if (b === 0) out = "1" + out; else break; }
  return out;
}

function varint(n) {
  if (n < 0xfd) return Uint8Array.of(n);
  return Uint8Array.of(0xfd, n & 0xff, n >> 8);
}

export function messageHash(message, magic = MOCK_MESSAGE_MAGIC) {
  const enc = new TextEncoder();
  const m = enc.encode(magic);
  const t = enc.encode(message);
  return sha256d(concatBytes(varint(m.length), m, varint(t.length), t));
}

export function p2pkhAddress(pubkeyCompressed, version = MOCK_P2PKH_VERSION) {
  return base58check(concatBytes(Uint8Array.of(version), ripemd160(sha256(pubkeyCompressed))));
}

export function makeWallet(version = MOCK_P2PKH_VERSION) {
  const sk = secp256k1.utils.randomSecretKey();
  const pk = secp256k1.getPublicKey(sk, true);
  return {
    address: p2pkhAddress(pk, version),
    pubkeyHex: bytesToHex(pk),
    signMessage(message) {
      const rec = secp256k1.sign(messageHash(message), sk, { prehash: false, format: "recovered" });
      const out = new Uint8Array(65);
      out[0] = 27 + rec[0] + 4; // compressed key
      out.set(rec.slice(1), 1);
      return Buffer.from(out).toString("base64");
    }
  };
}

/** Same check a Bitcoin-family node does in verifymessage. */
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

/** A random valid compressed secp256k1 key, for use as a takerKey. */
export function randomTakerKey() {
  return bytesToHex(secp256k1.getPublicKey(secp256k1.utils.randomSecretKey(), true));
}
