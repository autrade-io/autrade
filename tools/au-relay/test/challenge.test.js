// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { buildChallengeText, parseChallengeText, ChallengeStore } from "../src/challenge.js";
import { makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";

const w = makeWallet();
const takerKey = randomTakerKey();
const good = { address: w.address, takerKey, nonce: "ab".repeat(16), issuedAt: 1000, expiresAt: 1300 };
const text = buildChallengeText(good);

test("a well-formed challenge parses", () => {
  const r = parseChallengeText(text);
  assert.equal(r.ok, true);
  assert.equal(r.fields.takerKey, takerKey);
  assert.equal(r.fields.expiresAt, 1300);
});

test("rejects text that does not name AuTrade", () => {
  assert.equal(parseChallengeText(text.replace("AuTrade.io fee discount proof v1", "Some site proof v1")).reason, "CHALLENGE_NOT_FOR_AUTRADE");
});

test("rejects text that does not name AU mainnet", () => {
  assert.equal(parseChallengeText(text.replace("AU mainnet", "AU testnet")).reason, "CHALLENGE_NOT_AU_MAINNET");
  assert.equal(parseChallengeText(text.replace(" | network=AU mainnet", "")).reason, "CHALLENGE_NOT_AU_MAINNET");
});

test("rejects text without a takerKey", () => {
  assert.equal(parseChallengeText(text.replace(` | takerKey=${takerKey}`, "")).reason, "CHALLENGE_MISSING_TAKER_KEY");
  assert.equal(parseChallengeText(text.replace(takerKey, "02" + "00".repeat(32))).reason, "CHALLENGE_MISSING_TAKER_KEY");
});

test("rejects text without an expiry", () => {
  assert.equal(parseChallengeText(text.replace(" | expiresAt=1300", "")).reason, "CHALLENGE_MISSING_EXPIRY");
  assert.equal(parseChallengeText(text.replace("expiresAt=1300", "expiresAt=900")).reason, "CHALLENGE_BAD_EXPIRY");
});

test("rejects extra or repeated fields", () => {
  assert.equal(parseChallengeText(text + " | note=hi").ok, false);
  assert.equal(parseChallengeText(text + " | nonce=" + "cd".repeat(16)).ok, false);
});

test("a challenge can be used once and only before it expires", () => {
  const store = new ChallengeStore({ ttlSec: 300 });
  const c = store.issue({ address: w.address, takerKey, nowSec: 1000 });
  assert.equal(c.expiresAt, 1300);
  assert.equal(parseChallengeText(c.message).ok, true);
  assert.equal(store.take(c.challengeId, 1001).ok, true);
  assert.equal(store.take(c.challengeId, 1002).reason, "UNKNOWN_OR_USED_CHALLENGE");
  const c2 = store.issue({ address: w.address, takerKey, nowSec: 1000 });
  assert.equal(store.take(c2.challengeId, 1300).reason, "CHALLENGE_EXPIRED");
});
