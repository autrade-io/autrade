// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// End to end: HTTP relay <-> mock AU node (JSON-RPC over HTTP, real signmessage crypto).
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay } from "../src/relay.js";
import { createRelayServer } from "../src/server.js";
import { verifyAttestation, auRefFor, auRefKeyFor } from "../src/attestation.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";

let node, base, relay, server, clock;

async function setup({ chain = "main", legacy = false, options = {} } = {}) {
  node = await startMockAuNode({ chain, legacy });
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  clock = { t: 1_800_000_000 };
  relay = new AuRelay({ rpc, key: { kid: "test-1", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) }, options: { balanceCacheSec: 0, addressRequestsPerMinute: 1000, ...options }, now: () => clock.t });
  server = createRelayServer(relay, { allowedOrigins: ["http://localhost:8080"], perMinute: 1000, checksPerMinute: 1000, challengesPerMinute: 1000 });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  base = `http://127.0.0.1:${server.address().port}`;
}
async function teardown() {
  await new Promise((r) => server.close(r));
  await node.close();
}
async function post(path, body, headers = {}) {
  const res = await fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: typeof body === "string" ? body : JSON.stringify(body) });
  return { status: res.status, body: await res.json().catch(() => null), headers: res.headers };
}
async function prove(wallet, takerKey, { sign = (m) => wallet.signMessage(m), outpoints } = {}) {
  const c = await post("/v1/challenge", { address: wallet.address, takerKey });
  assert.equal(c.status, 200, JSON.stringify(c.body));
  const r = await post("/v1/attest", { challengeId: c.body.challengeId, signature: sign(c.body.message), ...(outpoints ? { outpoints } : {}) });
  return { ...r, challenge: c.body };
}
async function keys() {
  return (await (await fetch(base + "/v1/keys")).json()).keys;
}

before(() => setup());
after(() => teardown());

test("happy path: 0.0025 AU with 10 confirmations gives an eligible attestation", async () => {
  const w = makeWallet();
  const taker = randomTakerKey();
  node.addUtxo({ address: w.address, amount: "0.0025", confirmations: 10 });
  const r = await prove(w, taker);
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const att = r.body.attestation;
  assert.equal(att.eligible, true);
  assert.equal(att.kid, "test-1");
  assert.equal(att.auRef, auRefFor(w.address, auRefKeyFor(relay.key.secretKeyHex)));
  assert.notEqual(att.auRef, auRefFor(w.address), "keyed: a plain hash of the address does not match");
  assert.equal(att.expiresAt - att.issuedAt, 600);
  assert.ok(!JSON.stringify(r.body).includes(w.address), "the attestation must not carry the AU address");
  assert.match(r.challenge.message, /^AuTrade\.io fee discount proof v1 \| network=AU mainnet \| address=/);
  const v = verifyAttestation(att, { keys: await keys(), takerKey: taker, nowSec: clock.t + 1 });
  assert.equal(v.discount, true);
  assert.equal(verifyAttestation(att, { keys: await keys(), takerKey: randomTakerKey(), nowSec: clock.t }).reason, "TAKER_KEY_MISMATCH");
  assert.equal(verifyAttestation(att, { keys: await keys(), takerKey: taker, nowSec: clock.t + 600 }).reason, "EXPIRED");
});

test("signing a text without AuTrade, AU mainnet, the takerKey or the expiry is rejected", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 50 });
  const edits = [
    (m) => m.replace("AuTrade.io fee discount proof v1", "Login proof"),
    (m) => m.replace("AU mainnet", "AU testnet"),
    (m) => m.replace(/ \| takerKey=[0-9a-f]+/, ""),
    (m) => m.replace(/ \| expiresAt=\d+/, ""),
    (m) => m.replace(/expiresAt=\d+/, "expiresAt=9999999999")
  ];
  for (const edit of edits) {
    const r = await prove(w, randomTakerKey(), { sign: (m) => w.signMessage(edit(m)) });
    assert.equal(r.status, 400);
    assert.equal(r.body.error, "INVALID_SIGNATURE");
  }
});

test("a signature from another key, a garbage signature, a reused or expired challenge are rejected", async () => {
  const w = makeWallet();
  const thief = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 50 });
  assert.equal((await prove(w, randomTakerKey(), { sign: (m) => thief.signMessage(m) })).body.error, "INVALID_SIGNATURE");
  assert.equal((await prove(w, randomTakerKey(), { sign: () => "A".repeat(88) })).body.error, "INVALID_SIGNATURE");

  const c = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
  const sig = w.signMessage(c.body.message);
  assert.equal((await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig })).status, 200);
  assert.equal((await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig })).body.error, "UNKNOWN_OR_USED_CHALLENGE");

  const c2 = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
  clock.t += 300;
  assert.equal((await post("/v1/attest", { challengeId: c2.body.challengeId, signature: w.signMessage(c2.body.message) })).body.error, "CHALLENGE_EXPIRED");
});

test("UTXOs under 6 confirmations do not count", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "5", confirmations: 5 });
  assert.equal((await prove(w, randomTakerKey())).body.attestation.eligible, false);
  node.mine(1);
  assert.equal((await prove(w, randomTakerKey())).body.attestation.eligible, true);
});

test("mined coins under 100 confirmations do not count", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "50", confirmations: 99, coinbase: true });
  assert.equal((await prove(w, randomTakerKey())).body.attestation.eligible, false);
  node.mine(1);
  assert.equal((await prove(w, randomTakerKey())).body.attestation.eligible, true);
});

test("below 0.001 AU, or AU only in the mempool, is not eligible; exactly 0.001 is", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "0.00099999", confirmations: 10 });
  const mem = node.addUtxo({ address: w.address, amount: "10", inMempool: true });
  assert.equal((await prove(w, randomTakerKey())).body.attestation.eligible, false);
  assert.equal((await prove(w, randomTakerKey(), { outpoints: [mem] })).body.attestation.eligible, false);
  const w2 = makeWallet();
  node.addUtxo({ address: w2.address, amount: "0.001", confirmations: 6 });
  assert.equal((await prove(w2, randomTakerKey())).body.attestation.eligible, true);
});

test("outpoints that belong to another address are not counted", async () => {
  const w = makeWallet();
  const rich = makeWallet();
  const op = node.addUtxo({ address: rich.address, amount: "100", confirmations: 100 });
  assert.equal((await prove(w, randomTakerKey(), { outpoints: [op] })).body.attestation.eligible, false);
});

test("one AU address can vouch for at most 3 taker keys a day", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
  const takers = [randomTakerKey(), randomTakerKey(), randomTakerKey()];
  for (const t of takers) assert.equal((await prove(w, t)).status, 200);
  assert.equal((await prove(w, takers[0])).status, 200, "the same taker can renew");
  const r = await prove(w, randomTakerKey());
  assert.equal(r.status, 429);
  assert.equal(r.body.error, "ADDRESS_VOUCH_LIMIT");
  clock.t += 86400;
  assert.equal((await prove(w, randomTakerKey())).status, 200);
});

test("a chain tip that moves during the check asks for a retry without a new signature", async () => {
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
  const c = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
  const sig = w.signMessage(c.body.message);
  node.state.onTxOut = () => { node.mine(1); node.state.onTxOut = null; };
  const r1 = await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
  assert.equal(r1.status, 503);
  assert.equal(r1.body.error, "CHAIN_TIP_CHANGED_TRY_AGAIN");
  const r2 = await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
  assert.equal(r2.body.attestation.eligible, true);
});

test("bad input and HTTP limits", async () => {
  assert.equal((await post("/v1/challenge", { address: "x", takerKey: randomTakerKey() })).body.error, "BAD_ADDRESS");
  assert.equal((await post("/v1/challenge", { address: makeWallet().address, takerKey: "02" + "00".repeat(32) })).body.error, "BAD_TAKER_KEY");
  assert.equal((await post("/v1/challenge", "{not json")).body.error, "BAD_JSON");
  assert.equal((await post("/v1/challenge", "x".repeat(9000))).status, 413);
  assert.equal((await post("/v1/challenge", {}, { "Content-Type": "text/plain" })).status, 415);
  const res = await fetch(base + "/v1/keys", { headers: { Origin: "http://localhost:8080" } });
  assert.equal(res.headers.get("access-control-allow-origin"), "http://localhost:8080");
  const evil = await fetch(base + "/v1/keys", { headers: { Origin: "https://evil.example" } });
  assert.equal(evil.headers.get("access-control-allow-origin"), null);
  const k = await keys();
  assert.equal(k[0].alg, "ES256K");
  assert.match(k[0].public_key, /^0[23][0-9a-f]{64}$/);
});

test("a node that is not on AU mainnet is refused", async () => {
  await teardown();
  await setup({ chain: "test" });
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
  assert.equal((await prove(w, randomTakerKey())).body.error, "NODE_NOT_ON_AU_MAINNET");
});

test("an older node without scantxoutset: the holder sends outpoints, no new signature needed", async () => {
  await teardown();
  await setup({ legacy: true });
  const w = makeWallet();
  const op = node.addUtxo({ address: w.address, amount: "0.5", confirmations: 10 });
  const c = await post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
  const sig = w.signMessage(c.body.message);
  assert.equal((await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig })).body.error, "NEED_OUTPOINTS");
  const r = await post("/v1/attest", { challengeId: c.body.challengeId, signature: sig, outpoints: [op] });
  assert.equal(r.body.attestation.eligible, true);
});

test("the HTTP rate limit applies per caller", async () => {
  await teardown();
  node = await startMockAuNode();
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  relay = new AuRelay({ rpc, key: { kid: "t", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) } });
  server = createRelayServer(relay, { perMinute: 3 });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  base = `http://127.0.0.1:${server.address().port}`;
  const statuses = [];
  for (let i = 0; i < 5; i++) statuses.push((await post("/v1/challenge", { address: makeWallet().address, takerKey: randomTakerKey() })).status);
  assert.deepEqual(statuses, [200, 200, 200, 429, 429]);
});
