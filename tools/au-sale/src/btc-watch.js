// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Watch-only BTC receiving addresses for the sale: one new address per order,
// derived from an account extended PUBLIC key (zpub / vpub, BIP84 P2WPKH).
// The server never holds a BTC private key, so it can see payments but can
// never move the BTC. Only BIP32 public derivation (non-hardened) is used.
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { sha256 } from "@noble/hashes/sha2.js";
import { hmac } from "@noble/hashes/hmac.js";
import { sha512 } from "@noble/hashes/sha2.js";
import { ripemd160 } from "@noble/hashes/legacy.js";
import { bytesToHex, concatBytes, hexToBytes } from "@noble/hashes/utils.js";

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
/** Double SHA-256. */
const sha256d = (b) => sha256(sha256(b));
const N = secp256k1.Point.CURVE().n;

/**
 * Decodes base58check text.
 * @param {string} str At most 120 characters.
 * @returns {Uint8Array|null} Payload without the checksum, or null when invalid.
 */
export function base58checkDecode(str) {
  if (typeof str !== "string" || str.length === 0 || str.length > 120) return null;
  let n = 0n;
  for (const c of str) {
    const i = ALPHABET.indexOf(c);
    if (i < 0) return null;
    n = n * 58n + BigInt(i);
  }
  let hex = n === 0n ? "" : n.toString(16);
  if (hex.length % 2) hex = "0" + hex;
  let zeros = 0;
  for (const c of str) { if (c === "1") zeros++; else break; }
  const full = concatBytes(new Uint8Array(zeros), hex ? hexToBytes(hex) : new Uint8Array(0));
  if (full.length < 5) return null;
  const payload = full.slice(0, -4);
  const check = sha256d(payload).slice(0, 4);
  for (let i = 0; i < 4; i++) if (check[i] !== full[full.length - 4 + i]) return null;
  return payload;
}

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

// ---- bech32 (BIP173), segwit v0 only -------------------------------------
const CHARSET = "qpzry9x8gf2tvdw0s3jn54khce6mua7l";
/** Bech32 checksum function (BIP173). */
function polymod(values) {
  const GEN = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3];
  let chk = 1;
  for (const v of values) {
    const top = chk >> 25;
    chk = ((chk & 0x1ffffff) << 5) ^ v;
    for (let i = 0; i < 5; i++) if ((top >> i) & 1) chk ^= GEN[i];
  }
  return chk;
}
/** Bech32 human-readable-part expansion (BIP173). */
const hrpExpand = (hrp) => [...[...hrp].map((c) => c.charCodeAt(0) >> 5), 0, ...[...hrp].map((c) => c.charCodeAt(0) & 31)];
/**
 * Regroups bits, such as 8-bit bytes into 5-bit bech32 words.
 * @param {Iterable<number>} data
 * @param {number} from Bits per input value.
 * @param {number} to Bits per output value.
 * @param {boolean} pad Pad the last group with zeros.
 * @returns {number[]}
 */
function convertBits(data, from, to, pad) {
  let acc = 0, bits = 0;
  const out = [];
  const maxv = (1 << to) - 1;
  for (const value of data) {
    acc = (acc << from) | value;
    bits += from;
    while (bits >= to) { bits -= to; out.push((acc >> bits) & maxv); }
  }
  if (pad && bits > 0) out.push((acc << (to - bits)) & maxv);
  return out;
}
/**
 * Bech32 address for a segwit v0 program (P2WPKH).
 * @param {string} hrp "bc", "tb" or "bcrt".
 * @param {Uint8Array} program20 20-byte public key hash.
 * @returns {string}
 */
export function segwitV0Address(hrp, program20) {
  const data = [0, ...convertBits(program20, 8, 5, true)];
  const mod = polymod([...hrpExpand(hrp), ...data, 0, 0, 0, 0, 0, 0]) ^ 1;
  const checksum = [0, 1, 2, 3, 4, 5].map((i) => (mod >> (5 * (5 - i))) & 31);
  return hrp + "1" + [...data, ...checksum].map((d) => CHARSET[d]).join("");
}

// ---- extended public keys ---------------------------------------------------
// Version bytes: SLIP-132. zpub/vpub mean BIP84 P2WPKH; xpub/tpub are taken
// too, with the address type given separately (always P2WPKH here).
const VERSIONS = {
  "04b24746": { net: "main", name: "zpub" },
  "0488b21e": { net: "main", name: "xpub" },
  "045f1cf6": { net: "test", name: "vpub" },
  "043587cf": { net: "test", name: "tpub" }
};
export const HRP = { main: "bc", test: "tb", regtest: "bcrt" };

/**
 * Parses a zpub, xpub, vpub or tpub (account-level public key).
 * @param {string} str Extended public key text.
 * @returns {{net: string, kind: string, depth: number, chainCode: Uint8Array, key: Uint8Array}}
 * @throws {Error} When it is not a valid extended public key, uses an unknown
 *   version (for example a private key), or the key is not on the curve.
 * Security: private extended keys are refused; the sale never holds a BTC key.
 */
export function parseExtendedPublicKey(str) {
  const p = base58checkDecode(String(str || "").trim());
  if (!p || p.length !== 78) throw new Error("Not an extended public key.");
  const version = bytesToHex(p.slice(0, 4));
  const v = VERSIONS[version];
  if (!v) throw new Error("Use the account's zpub (mainnet) or vpub (testnet), not a private key.");
  const depth = p[4];
  const chainCode = p.slice(13, 45);
  const key = p.slice(45, 78);
  if (key[0] !== 2 && key[0] !== 3) throw new Error("Not a public key.");
  secp256k1.Point.fromBytes(key); // throws if not on the curve
  return { net: v.net, kind: v.name, depth, chainCode, key };
}

/**
 * BIP32 public child derivation (non-hardened only).
 * @param {{key: Uint8Array, chainCode: Uint8Array}} parent
 * @param {number} index 0 .. 2^31-1.
 * @returns {{key: Uint8Array, chainCode: Uint8Array}} Child public key and chain code.
 * @throws {Error} For a hardened or bad index, or the rare invalid child.
 */
function ckdPub({ key, chainCode }, index) {
  if (!Number.isInteger(index) || index < 0 || index >= 0x80000000) throw new Error("Only non-hardened public derivation.");
  const data = concatBytes(key, Uint8Array.of(index >>> 24, (index >>> 16) & 0xff, (index >>> 8) & 0xff, index & 0xff));
  const I = hmac(sha512, chainCode, data);
  const il = BigInt("0x" + bytesToHex(I.slice(0, 32)));
  if (il >= N) throw new Error("Invalid child (try the next index).");
  const child = secp256k1.Point.BASE.multiply(il === 0n ? 1n : il).add(secp256k1.Point.fromBytes(key));
  if (il === 0n) throw new Error("Invalid child (try the next index).");
  return { key: child.toBytes(true), chainCode: I.slice(32) };
}

/** RIPEMD-160 of SHA-256 (the hash in P2PKH and P2WPKH scripts). */
export const hash160 = (b) => ripemd160(sha256(b));

/**
 * Receiving address number `index` (path …/0/index under the account key).
 * network: "main" | "test" | "regtest" (regtest uses a vpub/tpub).
 * @param {object} account Result of parseExtendedPublicKey.
 * @param {number} index Address number.
 * @param {string} [network] Defaults to the key's network.
 * @returns {{index: number, address: string, scriptPubKeyHex: string}}
 * @throws {Error} From ckdPub.
 */
export function receiveAddress(account, index, network = account.net) {
  const ext = ckdPub(ckdPub(account, 0), index);
  const program = hash160(ext.key);
  return {
    index,
    address: segwitV0Address(HRP[network], program),
    scriptPubKeyHex: "0014" + bytesToHex(program)
  };
}

/**
 * Electrum protocol script hash: sha256 of the output script, byte-reversed, hex.
 * @param {string} scriptPubKeyHex Output script in hex.
 * @returns {string} 64 hex characters.
 */
export function electrumScriptHash(scriptPubKeyHex) {
  return bytesToHex(sha256(hexToBytes(scriptPubKeyHex)).reverse());
}
