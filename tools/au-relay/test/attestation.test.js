// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { auRefFor, publicKeyHexFromSecret, signAttestation, verifyAttestation } from "../src/attestation.js";
import { randomTakerKey } from "./fixtures/au-wallet.js";

const sk = bytesToHex(secp256k1.utils.randomSecretKey());
const keys = [{ kid: "relay-1", alg: "ES256K", public_key: publicKeyHexFromSecret(sk), valid_from: 1000, valid_until: null }];
const now = 1_800_000_000;
const taker = randomTakerKey();
const make = (over = {}) => signAttestation(
  { takerKey: taker, auRef: auRefFor("AXXXaddress"), eligible: true, issuedAt: now, expiresAt: now + 600, ...over },
  { kid: "relay-1", secretKeyHex: sk }
);

test("a fresh attestation verifies against kid and expiresAt", () => {
  const att = make();
  assert.deepEqual(Object.keys(att), ["v", "kid", "takerKey", "auRef", "eligible", "issuedAt", "expiresAt", "sig"]);
  assert.equal(att.sig.length, 128);
  const r = verifyAttestation(att, { keys, takerKey: taker, nowSec: now + 10 });
  assert.deepEqual(r, { ok: true, reason: "OK", eligible: true, discount: true });
});

test("eligible:false verifies but gives no discount", () => {
  const r = verifyAttestation(make({ eligible: false }), { keys, takerKey: taker, nowSec: now });
  assert.equal(r.ok, true);
  assert.equal(r.discount, false);
});

test("an attestation presented by another taker is rejected", () => {
  const r = verifyAttestation(make(), { keys, takerKey: randomTakerKey(), nowSec: now });
  assert.equal(r.reason, "TAKER_KEY_MISMATCH");
});

test("copying an attestation onto another takerKey breaks the signature", () => {
  const other = randomTakerKey();
  const copied = { ...make(), takerKey: other };
  assert.equal(verifyAttestation(copied, { keys, takerKey: other, nowSec: now }).reason, "BAD_SIGNATURE");
});

test("expired attestations are rejected", () => {
  const att = make();
  assert.equal(verifyAttestation(att, { keys, takerKey: taker, nowSec: now + 600 }).reason, "EXPIRED");
  assert.equal(verifyAttestation(att, { keys, takerKey: taker, nowSec: now + 599 }).ok, true);
});

test("any changed field breaks the signature", () => {
  for (const change of [{ eligible: false }, { expiresAt: now + 601 }, { issuedAt: now - 1 }, { auRef: auRefFor("other") }]) {
    const att = { ...make(), ...change };
    assert.equal(verifyAttestation(att, { keys, takerKey: taker, nowSec: now + 1 }).reason, "BAD_SIGNATURE", JSON.stringify(change));
  }
});

test("unknown kid, retired key, wrong alg and signing with another key are rejected", () => {
  const att = make();
  assert.equal(verifyAttestation({ ...att, kid: "relay-2" }, { keys, takerKey: taker, nowSec: now }).reason, "UNKNOWN_KID");
  assert.equal(verifyAttestation(att, { keys: [{ ...keys[0], valid_until: now - 1 }], takerKey: taker, nowSec: now }).reason, "KEY_RETIRED");
  assert.equal(verifyAttestation(att, { keys: [{ ...keys[0], alg: "EdDSA" }], takerKey: taker, nowSec: now }).reason, "UNSUPPORTED_ALG");
  const forged = signAttestation({ takerKey: taker, auRef: att.auRef, eligible: true, issuedAt: now, expiresAt: now + 600 }, { kid: "relay-1", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) });
  assert.equal(verifyAttestation(forged, { keys, takerKey: taker, nowSec: now }).reason, "BAD_SIGNATURE");
});

test("lifetime limits, future issue time and extra fields are rejected", () => {
  assert.equal(verifyAttestation(make({ expiresAt: now + 3600 }), { keys, takerKey: taker, nowSec: now }).reason, "LIFETIME_TOO_LONG");
  assert.equal(verifyAttestation(make(), { keys, takerKey: taker, nowSec: now - 120 }).reason, "ISSUED_IN_FUTURE");
  assert.equal(verifyAttestation({ ...make(), extra: 1 }, { keys, takerKey: taker, nowSec: now }).reason, "UNKNOWN_FIELD");
  assert.equal(verifyAttestation({ ...make(), v: 2 }, { keys, takerKey: taker, nowSec: now }).reason, "UNSUPPORTED_VERSION");
  assert.equal(verifyAttestation(null, { keys, takerKey: taker, nowSec: now }).reason, "MALFORMED");
});

test("a high-S copy of a valid signature is rejected", () => {
  const att = make();
  const s = BigInt("0x" + att.sig.slice(64));
  const highS = (secp256k1.Point.Fn.ORDER - s).toString(16).padStart(64, "0");
  assert.equal(verifyAttestation({ ...att, sig: att.sig.slice(0, 64) + highS }, { keys, takerKey: taker, nowSec: now }).reason, "BAD_SIGNATURE");
});
