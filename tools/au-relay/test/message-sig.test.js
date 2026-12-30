// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The relay's own check of AurumCoin "Sign message" signatures (both wallet kinds),
// and the read-only balance answer.
import { test } from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay } from "../src/relay.js";
import { createRelayServer } from "../src/server.js";
import { MESSAGE_MAGICS, isAuP2pkhAddress, messageHash, p2pkhAddress, verifySignedMessage } from "../src/message-sig.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { randomTakerKey } from "./fixtures/au-wallet.js";

// A wallet with AU mainnet addresses (version 0) that signs with a chosen magic.
function auWallet(magic) {
  const sk = secp256k1.utils.randomSecretKey();
  const pk = secp256k1.getPublicKey(sk, true);
  return {
    address: p2pkhAddress(pk),
    sign(message) {
      const rec = secp256k1.sign(messageHash(message, magic), sk, { prehash: false, format: "recovered" });
      const out = new Uint8Array(65);
      out[0] = 27 + rec[0] + 4;
      out.set(rec.slice(1), 1);
      return Buffer.from(out).toString("base64");
    }
  };
}

test("both wallet kinds verify: v32 (Bitcoin magic) and 0.12 (Aurumcoin magic)", () => {
  for (const magic of MESSAGE_MAGICS) {
    const w = auWallet(magic);
    assert.equal(w.address[0], "1");
    assert.equal(isAuP2pkhAddress(w.address), true);
    const sig = w.sign("hello AU");
    assert.equal(verifySignedMessage(w.address, sig, "hello AU"), true, magic);
    assert.equal(verifySignedMessage(w.address, sig, "hello AU!"), false);
    assert.equal(verifySignedMessage(auWallet(magic).address, sig, "hello AU"), false);
  }
});

test("vectors from the AurumCoin v32 wallet's own tests (src/test/util_tests.cpp)", () => {
  const sig = "IPojfrX2dfPnH26UegfbGQQLrdK844DlHq5157/P6h57WyuS/Qsl+h/WSVGDF4MUi4rWSswW38oimDYfNNUBUOk=";
  assert.equal(verifySignedMessage("15CRxFdyRpGZLW9w8HnHvVduizdL5jKNbs", sig, "Trust no one"), true);
  assert.equal(verifySignedMessage("15CRxFdyRpGZLW9w8HnHvVduizdL5jKNbs", sig, "I never signed this"), false);
  assert.equal(verifySignedMessage("11canuhp9X2NocwCq7xNrQYTmUgZAnLK3", "IIcaIENoYW5jZWxsb3Igb24gYnJpbmsgb2Ygc2Vjb25kIGJhaWxvdXQgZm9yIGJhbmtzIAaHRtbCeDZINyavx14=", "Trust me"), true);
  assert.equal(verifySignedMessage("1KqbBpLy5FARmTPD4VZnDDpYjkUvkr82Pm", "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=", "x"), false);
});

test("malformed signatures are not valid and never throw", () => {
  const w = auWallet(MESSAGE_MAGICS[0]);
  for (const bad of ["", "not base64!!", Buffer.alloc(65).toString("base64"), Buffer.alloc(64, 1).toString("base64"), null, 7]) {
    assert.equal(verifySignedMessage(w.address, bad, "x"), false);
  }
  assert.equal(isAuP2pkhAddress("1BoatSLRHtKNngkdXEeobR76b53LETtpyT"), true);
  assert.equal(isAuP2pkhAddress("1BoatSLRHtKNngkdXEeobR76b53LETtpyU"), false);
  assert.equal(isAuP2pkhAddress("3J98t1WpEZ73CNmQviecrnyiWrnqRhWNLy"), false); // P2SH
});

async function withRelay(fn) {
  const node = await startMockAuNode();
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  const clock = { t: 1_800_000_000 };
  const relay = new AuRelay({ rpc, key: { kid: "t", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) }, options: { balanceCacheSec: 0, addressRequestsPerMinute: 1000 }, now: () => clock.t });
  const server = createRelayServer(relay, { perMinute: 1000, checksPerMinute: 1000, challengesPerMinute: 1000 });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = async (path, body) => {
    const res = await fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  try {
    await fn({ node, post });
  } finally {
    await new Promise((r) => server.close(r));
    await node.close();
  }
}

test("attest accepts a v32-wallet signature without asking the node", async () => {
  await withRelay(async ({ node, post }) => {
    const w = auWallet("Bitcoin Signed Message:\n");
    node.addUtxo({ address: w.address, amount: "0.002", confirmations: 10 });
    const c = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    const before = node.state.calls.verifymessage || 0;
    const r = await post("/v1/attest", { challengeId: c.body.challengeId, signature: w.sign(c.body.message) });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.attestation.eligible, true);
    assert.equal(node.state.calls.verifymessage || 0, before, "the local check was enough");
  });
});

test("a wrong signature still fails after the node is asked too", async () => {
  await withRelay(async ({ node, post }) => {
    const w = auWallet("Bitcoin Signed Message:\n");
    const other = auWallet("Bitcoin Signed Message:\n");
    node.addUtxo({ address: w.address, amount: "0.002", confirmations: 10 });
    const c = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    const r = await post("/v1/attest", { challengeId: c.body.challengeId, signature: other.sign(c.body.message) });
    assert.equal(r.status, 400);
    assert.equal(r.body.error, "INVALID_SIGNATURE");
    assert.ok((node.state.calls.verifymessage || 0) >= 1);
  });
});

test("/v1/balance reads confirmed and waiting AU, with no attestation", async () => {
  await withRelay(async ({ node, post }) => {
    const w = auWallet("Bitcoin Signed Message:\n");
    node.addUtxo({ address: w.address, amount: "0.0007", confirmations: 10 });
    node.addUtxo({ address: w.address, amount: "0.0005", confirmations: 2 });
    let r = await post("/v1/balance", { address: w.address });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.confirmed_au, "0.0007");
    assert.equal(r.body.waiting_au, "0.0005");
    assert.equal(r.body.meets_minimum, false);
    assert.equal(r.body.minimum_au, "0.001");
    assert.equal(r.body.attestation, undefined);
    assert.equal(r.body.check.source_mode, "full_scan");
    node.addUtxo({ address: w.address, amount: "0.001", confirmations: 6 });
    r = await post("/v1/balance", { address: w.address });
    assert.equal(r.body.confirmed_au, "0.0017");
    assert.equal(r.body.meets_minimum, true);
    r = await post("/v1/balance", { address: "not-an-address" });
    assert.equal(r.status, 400);
    assert.equal(r.body.error, "BAD_ADDRESS");
    r = await post("/v1/balance", { address: auWallet(MESSAGE_MAGICS[0]).address });
    assert.equal(r.body.confirmed_au, "0");
  });
});
