// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Fixes from the Dec 30 outside review: nobody without the link token can
// use up the per-address limit that renew and unlink rely on, open
// challenges cannot fill the relay, and the shared node budget always keeps
// room for wallets that are already linked.
import { test } from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay } from "../src/relay.js";
import { createRelayServer } from "../src/server.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { base58check, makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";
import { randomBytes } from "node:crypto";

/** A random, well-formed AU-style address that nobody holds. */
const someAddress = () => base58check(Uint8Array.from([0x17, ...randomBytes(20)]));

const newKey = () => ({ kid: "r", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) });

/** A relay over HTTP with the production per-address limits and a mock node. */
async function world(options = {}, serverOpts = {}) {
  const node = await startMockAuNode();
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  const clock = { t: 1_800_000_000 };
  const relay = new AuRelay({ rpc, key: newKey(), options: { balanceCacheSec: 0, ...options }, now: () => clock.t });
  const server = createRelayServer(relay, { perMinute: 100000, checksPerMinute: 100000, balancePerMinute: 100000, challengesPerMinute: 100000, ...serverOpts });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  /** POSTs JSON and returns status and body. */
  const post = async (path, body) => {
    const res = await fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    return { status: res.status, body: await res.json() };
  };
  /** Links wallet w to taker and returns the attest answer. */
  const prove = async (w, taker) => {
    const c = await post("/v1/challenge", { address: w.address, takerKey: taker });
    return post("/v1/attest", { challengeId: c.body.challengeId, signature: w.signMessage(c.body.message) });
  };
  const close = async () => { await new Promise((r) => server.close(r)); await node.close(); };
  return { node, clock, relay, post, prove, close };
}

test("claim 3: 50 challenges a minute from a stranger for an address do not stop its owner's renew", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const linked = await w0.prove(w, taker);
    assert.equal(linked.body.result, "eligible");
    for (let i = 0; i < 50; i++) await w0.post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    const r = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: linked.body.linkToken });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.result, "eligible");
  } finally { await w0.close(); }
});

test("claim 3: renew calls with a wrong token, read-only balance calls and bad signatures do not stop the owner's renew", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const linked = await w0.prove(w, taker);
    for (let i = 0; i < 30; i++) {
      const bad = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: "0".repeat(32) });
      assert.equal(bad.body.error, "NOT_LINKED");
    }
    for (let i = 0; i < 30; i++) await w0.post("/v1/balance", { address: w.address });
    for (let i = 0; i < 20; i++) {
      const c = await w0.post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
      await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: "A".repeat(88) });
    }
    for (let i = 0; i < 30; i++) await w0.post("/v1/unlink", { address: w.address, takerKey: taker, linkToken: "1".repeat(32) });
    const r = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: linked.body.linkToken });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.result, "eligible");
    // the owner can still sign again for a new trading wallet
    const again = await w0.prove(w, randomTakerKey());
    assert.equal(again.status, 200, JSON.stringify(again.body));
  } finally { await w0.close(); }
});

test("claim 3: the owner's own renewals are still limited per link", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const linked = await w0.prove(w, taker);
    const codes = [];
    for (let i = 0; i < 15; i++) codes.push((await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: linked.body.linkToken })).status);
    assert.ok(codes.includes(429), "a flood of renewals for one link is limited");
    assert.equal(codes.filter((c) => c === 200).length, 12);
    w0.clock.t += 61;
    const later = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: linked.body.linkToken });
    assert.equal(later.status, 200);
  } finally { await w0.close(); }
});

test("claim 4: 20,000 challenges in five minutes never make the relay answer BUSY, and the relay keeps nothing for them", async () => {
  const w0 = await world();
  try {
    const takers = Array.from({ length: 20 }, () => randomTakerKey());
    for (let i = 0; i < 20000; i++) {
      const c = w0.relay.createChallenge({ address: someAddress(), takerKey: takers[i % takers.length] });
      assert.ok(c.challengeId);
      if (i % 5000 === 4999) w0.clock.t += 60;
    }
    assert.equal(w0.relay.challenges.storedCount(), 0);
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const r = await w0.prove(w, randomTakerKey());
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.equal(r.body.result, "eligible");
  } finally { await w0.close(); }
});

test("claim 4: a stateless challenge is still single use, expires, and cannot be changed", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const c = await w0.post("/v1/challenge", { address: w.address, takerKey: taker });
    const sig = w.signMessage(c.body.message);
    const first = await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
    assert.equal(first.status, 200);
    const replay = await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
    assert.equal(replay.body.error, "UNKNOWN_OR_USED_CHALLENGE");
    // an id with one character changed is refused
    const c2 = await w0.post("/v1/challenge", { address: w.address, takerKey: taker });
    const id = c2.body.challengeId;
    const flipped = id.slice(0, -1) + (id.endsWith("A") ? "B" : "A");
    const bad = await w0.post("/v1/attest", { challengeId: flipped, signature: w.signMessage(c2.body.message) });
    assert.equal(bad.body.error, "UNKNOWN_OR_USED_CHALLENGE");
    // the right id after its lifetime is refused
    w0.clock.t += 301;
    const late = await w0.post("/v1/attest", { challengeId: id, signature: w.signMessage(c2.body.message) });
    assert.equal(late.body.error, "CHALLENGE_EXPIRED");
    // an id from another relay key is refused
    const other = await world();
    try {
      const c3 = await other.post("/v1/challenge", { address: w.address, takerKey: taker });
      const foreign = await w0.post("/v1/attest", { challengeId: c3.body.challengeId, signature: w.signMessage(c3.body.message) });
      assert.equal(foreign.body.error, "UNKNOWN_OR_USED_CHALLENGE");
    } finally { await other.close(); }
  } finally { await w0.close(); }
});

test("claim 4: junk and oversized challenge ids are refused without a crash", async () => {
  const w0 = await world();
  try {
    for (const challengeId of ["", "x", "A".repeat(5000), 42, null, { a: 1 }, "..", "a.b.c"]) {
      const r = await w0.post("/v1/attest", { challengeId, signature: "A".repeat(88) });
      assert.equal(r.status, 400, JSON.stringify({ challengeId, r }));
      assert.equal(r.body.error, "UNKNOWN_OR_USED_CHALLENGE");
    }
  } finally { await w0.close(); }
});

test("also found: strangers using up the shared node budget do not stop renewals of linked wallets", async () => {
  const w0 = await world({ nodeChecksPerMinute: 20, renewNodeChecksPerMinute: 20 });
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const linked = await w0.prove(w, taker);
    // many different addresses, as from many IP addresses, fill the shared budget
    let busy = 0;
    for (let i = 0; i < 40; i++) {
      const r = await w0.post("/v1/balance", { address: someAddress() });
      if (r.body.error === "BUSY") busy++;
    }
    assert.ok(busy > 0, "the shared budget is used up");
    const r = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken: linked.body.linkToken });
    assert.equal(r.status, 200, JSON.stringify(r.body));
  } finally { await w0.close(); }
});

test("claim 4: an open challenge still works after the relay restarts with the same key", async () => {
  const node = await startMockAuNode();
  try {
    const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
    const key = newKey();
    const clock = { t: 1_800_000_000 };
    const a = new AuRelay({ rpc, key, options: { balanceCacheSec: 0 }, now: () => clock.t });
    const w = makeWallet();
    node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const c = a.createChallenge({ address: w.address, takerKey: randomTakerKey() });
    const b = new AuRelay({ rpc, key, options: { balanceCacheSec: 0 }, now: () => clock.t });
    const r = await b.attest({ challengeId: c.challengeId, signature: w.signMessage(c.message) });
    assert.equal(r.result, "eligible");
  } finally { await node.close(); }
});

test("claim 4: new challenges have a per-IP limit of their own (10 a minute)", async () => {
  const w0 = await world({}, { challengesPerMinute: 10 });
  try {
    const codes = [];
    for (let i = 0; i < 11; i++) codes.push((await w0.post("/v1/challenge", { address: someAddress(), takerKey: randomTakerKey() })).status);
    assert.deepEqual(codes, [...Array(10).fill(200), 429]);
  } finally { await w0.close(); }
});

test("claim 4: the list of used challenges stays bounded and forgets expired ones", async () => {
  const { ChallengeStore } = await import("../src/challenge.js");
  const store = new ChallengeStore({ ttlSec: 300, maxUsed: 50 });
  const w = makeWallet();
  const tk = randomTakerKey();
  for (let i = 0; i < 200; i++) assert.equal(store.take(store.issue({ address: w.address, takerKey: tk, nowSec: 1000 }).challengeId, 1001).ok, true);
  assert.ok(store.storedCount() <= 50);
  store.take(store.issue({ address: w.address, takerKey: tk, nowSec: 2000 }).challengeId, 2001);
  assert.equal(store.storedCount(), 1, "expired entries are dropped");
});
