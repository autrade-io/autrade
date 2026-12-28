// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { pbkdf2 } from "@noble/hashes/pbkdf2.js";
import { hmac } from "@noble/hashes/hmac.js";
import { sha512 } from "@noble/hashes/sha2.js";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex, concatBytes } from "@noble/hashes/utils.js";
import { base58check, electrumScriptHash, parseExtendedPublicKey, receiveAddress } from "../src/btc-watch.js";

// BIP84 test vector (abandon x11 about).
const ZPUB = "zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs";

test("BIP84 vector: zpub gives the published receiving addresses", () => {
  const acct = parseExtendedPublicKey(ZPUB);
  assert.equal(acct.net, "main");
  assert.equal(receiveAddress(acct, 0).address, "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu");
  assert.equal(receiveAddress(acct, 1).address, "bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g");
});

test("independent check: the zpub equals the one derived privately from the BIP39 seed", () => {
  const mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about";
  const seed = pbkdf2(sha512, new TextEncoder().encode(mnemonic), new TextEncoder().encode("mnemonic"), { c: 2048, dkLen: 64 });
  const N = secp256k1.Point.CURVE().n;
  let I = hmac(sha512, new TextEncoder().encode("Bitcoin seed"), seed);
  let k = BigInt("0x" + bytesToHex(I.slice(0, 32)));
  let c = I.slice(32);
  for (const idx of [0x80000054, 0x80000000, 0x80000000]) {
    const kb = Uint8Array.from(Buffer.from(k.toString(16).padStart(64, "0"), "hex"));
    const data = concatBytes(Uint8Array.of(0), kb, Uint8Array.of(idx >>> 24, (idx >>> 16) & 0xff, (idx >>> 8) & 0xff, idx & 0xff));
    I = hmac(sha512, c, data);
    k = (BigInt("0x" + bytesToHex(I.slice(0, 32))) + k) % N;
    c = I.slice(32);
  }
  const kb = Uint8Array.from(Buffer.from(k.toString(16).padStart(64, "0"), "hex"));
  const acct = { net: "main", key: secp256k1.getPublicKey(kb, true), chainCode: c };
  assert.equal(receiveAddress(acct, 0).address, "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu");
  assert.deepEqual(bytesToHex(acct.key), bytesToHex(parseExtendedPublicKey(ZPUB).key));
});

test("private keys and junk are refused", () => {
  // A zprv (private) version prefix with otherwise valid bytes.
  const fakePriv = new Uint8Array(78);
  fakePriv.set([0x04, 0xb2, 0x43, 0x0c]);
  assert.throws(() => parseExtendedPublicKey(base58check(fakePriv)), /not a private key/);
  assert.throws(() => parseExtendedPublicKey("hello"));
  assert.throws(() => parseExtendedPublicKey(base58check(new Uint8Array(78))));
});

test("Electrum script hash of a P2WPKH script is 64 hex characters, reversed sha256", () => {
  const { scriptPubKeyHex } = receiveAddress(parseExtendedPublicKey(ZPUB), 0);
  assert.match(scriptPubKeyHex, /^0014[0-9a-f]{40}$/);
  assert.match(electrumScriptHash(scriptPubKeyHex), /^[0-9a-f]{64}$/);
});
