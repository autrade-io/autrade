// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Protections added before the relay goes on a public server: limits per IP
// and per AU address, a cap on node checks for everyone together, the
// balance cache with in-flight joining, a clear split between "service
// unavailable" and "verification failed", and the check details.
import { test } from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay, RelayError, errorKind } from "../src/relay.js";
import { createRelayServer, ipBucket } from "../src/server.js";
import { BalanceCache, ConcurrencyGate, SlidingWindowLimiter } from "../src/limits.js";
import { verifyAttestation } from "../src/attestation.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";

const newKey = () => ({ kid: "h", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) });

/** A client whose node can be switched off, as when the node is down or unreachable. */
class FlakyRpc extends AuRpcClient {
  constructor(opts) { super(opts); this.down = false; }
  async call(method, params) {
    if (this.down) throw new Error(`RPC transport error on ${method}: connect ECONNREFUSED`);
    return super.call(method, params);
  }
}

async function world(options = {}, serverOpts = {}) {
  const node = await startMockAuNode();
  const rpc = new FlakyRpc({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  const clock = { t: 1_800_000_000 };
  const relay = new AuRelay({ rpc, key: newKey(), options, now: () => clock.t });
  const server = createRelayServer(relay, { perMinute: 1000, checksPerMinute: 1000, challengesPerMinute: 1000, ...serverOpts });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = async (path, body) => {
    const res = await fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    return { status: res.status, body: await res.json(), retryAfter: res.headers.get("retry-after") };
  };
  const prove = async (w, takerKey, extra = {}) => {
    const c = await post("/v1/challenge", { address: w.address, takerKey });
    return post("/v1/attest", { challengeId: c.body.challengeId, signature: w.signMessage(c.body.message), ...extra });
  };
  const close = async () => { await new Promise((r) => server.close(r)); await node.close(); };
  return { node, rpc, clock, relay, post, prove, close };
}

test("a burst of 20 renewals for one address reaches the node once; after 300 s it asks again", async () => {
  const w0 = await world({ addressRequestsPerMinute: 1000 });
  try {
    const w = makeWallet();
    const taker = randomTakerKey();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const proved = await w0.prove(w, taker);
    assert.equal(proved.body.result, "eligible");
    const linkToken = proved.body.linkToken;
    const before = { ...w0.node.state.calls };
    w0.clock.t += 1;
    const burst = await Promise.all(Array.from({ length: 20 }, () => w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken })));
    assert.ok(burst.every((r) => r.status === 200 && r.body.result === "eligible"));
    assert.equal((w0.node.state.calls.scantxoutset || 0) - (before.scantxoutset || 0), 0, "the attest's result was reused");
    assert.ok(burst.every((r) => r.body.check.cached === true));
    w0.clock.t += 300;
    const fresh = await w0.post("/v1/renew", { address: w.address, takerKey: taker, linkToken });
    assert.equal(fresh.body.check.cached, false);
    assert.equal(w0.node.state.calls.scantxoutset - (before.scantxoutset || 0), 1);
  } finally {
    await w0.close();
  }
});

test("joined in flight: requests that arrive while the node is still answering share one check", async () => {
  const cache = new BalanceCache({ ttlMs: 300000 });
  let calls = 0;
  let release;
  const gate = new Promise((r) => { release = r; });
  const loader = async () => { calls++; await gate; return { ok: true, matureBaseUnits: 1n }; };
  const all = Promise.all(Array.from({ length: 50 }, () => cache.get("AU1|scan", 1000, loader)));
  release();
  const out = await all;
  assert.equal(calls, 1);
  assert.equal(out.filter((o) => o.cached === false).length, 1);
  const failed = new BalanceCache({ ttlMs: 300000 });
  let n = 0;
  await failed.get("k", 1, async () => { n++; return { ok: false, reason: "NEED_OUTPOINTS" }; });
  await failed.get("k", 2, async () => { n++; return { ok: false, reason: "NEED_OUTPOINTS" }; });
  assert.equal(n, 2, "a failed check is not kept");
});

test("one AU address: at most 12 signed proofs a minute from all callers together; challenges are not counted per address (Dec 30 change)", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    // Dec 30: a challenge proves nothing and stores nothing, so it no longer
    // counts per address; before, 12 of them locked the address's holder out.
    for (let i = 0; i < 30; i++) w0.relay.createChallenge({ address: w.address, takerKey: randomTakerKey() });
    const taker = randomTakerKey();
    const statuses = [];
    for (let i = 0; i < 13; i++) statuses.push((await w0.prove(w, taker)).status);
    assert.deepEqual(statuses, [...Array(12).fill(200), 429]);
    const other = makeWallet();
    w0.node.addUtxo({ address: other.address, amount: "1", confirmations: 10 });
    assert.equal((await w0.prove(other, randomTakerKey())).status, 200); // another address is fine
    w0.clock.t += 60;
    assert.equal((await w0.prove(w, taker)).status, 200);
  } finally {
    await w0.close();
  }
});

test("node checks for everyone together are capped, so many IPs or many addresses cannot overload the node", async () => {
  const w0 = await world({ nodeChecksPerMinute: 4 });
  try {
    const results = [];
    for (let i = 0; i < 3; i++) {
      const w = makeWallet();
      results.push(await w0.prove(w, randomTakerKey())); // each proof: verifymessage + balance = 2 checks
    }
    assert.deepEqual(results.map((r) => r.status), [200, 200, 503]);
    assert.equal(results[2].body.error, "BUSY");
    assert.equal(results[2].body.kind, "service_unavailable");
  } finally {
    await w0.close();
  }
  const g = new ConcurrencyGate({ max: 1, queueMax: 0 });
  let release;
  const first = g.run(() => new Promise((r) => { release = r; }));
  await assert.rejects(g.run(async () => 1), (e) => e.code === "BUSY");
  release();
  await first;
});

test("per IP: requests that reach the node have their own, tighter limit", async () => {
  const w0 = await world({ addressRequestsPerMinute: 1000 }, { checksPerMinute: 2 });
  try {
    const statuses = [];
    for (let i = 0; i < 3; i++) statuses.push((await w0.prove(makeWallet(), randomTakerKey())).status);
    assert.deepEqual(statuses, [200, 200, 429]);
  } finally {
    await w0.close();
  }
});

test("node down: service_unavailable, retryable, standard fee, no attestation; the same signature works once it is back", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const c = await w0.post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    const sig = w.signMessage(c.body.message);
    w0.rpc.down = true;
    const r = await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
    assert.equal(r.status, 503);
    assert.deepEqual(r.body, { error: "NODE_UNAVAILABLE", kind: "service_unavailable", retryable: true, fallback: "standard_fee" });
    assert.equal(r.retryAfter, "30");
    w0.rpc.down = false;
    const again = await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: sig });
    assert.equal(again.body.result, "eligible");
  } finally {
    await w0.close();
  }
});

test("verification failed is told apart from a service problem, and never says eligible", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    const bad = await w0.prove(w, randomTakerKey(), {});
    assert.equal(bad.status, 200);
    const c = await w0.post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    const wrong = await w0.post("/v1/attest", { challengeId: c.body.challengeId, signature: makeWallet().signMessage(c.body.message) });
    assert.equal(wrong.status, 400);
    assert.deepEqual(wrong.body, { error: "INVALID_SIGNATURE", kind: "verification_failed", retryable: false, fallback: "standard_fee" });
    const notLinked = await w0.post("/v1/renew", { address: w.address, takerKey: randomTakerKey() });
    assert.equal(notLinked.body.kind, "verification_failed");
    w0.clock.t += 301;
    const c2 = await w0.post("/v1/challenge", { address: w.address, takerKey: randomTakerKey() });
    w0.clock.t += 300;
    const expired = await w0.post("/v1/attest", { challengeId: c2.body.challengeId, signature: w.signMessage(c2.body.message) });
    assert.equal(expired.body.kind, "verification_failed");
    for (const r of [wrong, notLinked, expired]) {
      assert.equal(r.body.attestation, undefined);
      assert.equal(r.body.result, undefined);
    }
    // An attestation checked by a maker for another taker key is a verification failure too.
    const v = verifyAttestation(bad.body.attestation, { keys: w0.relay.keysDocument().keys, takerKey: randomTakerKey(), nowSec: w0.clock.t });
    assert.equal(v.discount, false);
    assert.equal(v.reason, "TAKER_KEY_MISMATCH");
    for (const code of ["NODE_UNAVAILABLE", "BUSY", "CHAIN_TIP_CHANGED_TRY_AGAIN", "NODE_NOT_ON_AU_MAINNET"]) assert.equal(errorKind(code), "service_unavailable", code);
    for (const code of ["INVALID_SIGNATURE", "CHALLENGE_EXPIRED", "UNKNOWN_OR_USED_CHALLENGE", "NOT_LINKED", "CHALLENGE_NOT_AU_MAINNET"]) assert.equal(errorKind(code), "verification_failed", code);
    assert.equal(new RelayError("ADDRESS_VOUCH_LIMIT", 429).kind, "rate_limited");
  } finally {
    await w0.close();
  }
});

test("answers carry block_height, confirmations and source_mode", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "0.5", confirmations: 9 });
    w0.node.addUtxo({ address: w.address, amount: "0.5", confirmations: 40 });
    const r = await w0.prove(w, randomTakerKey());
    assert.deepEqual(
      { ...r.body.check, checked_at: undefined },
      { block_height: 1000, confirmations: { required: 6, required_mined: 100, lowest_counted: 9 }, source_mode: "full_scan", cached: false, checked_at: undefined }
    );
    assert.equal(r.body.check.checked_at, w0.clock.t);
    const w2 = makeWallet();
    const op = w0.node.addUtxo({ address: w2.address, amount: "1", confirmations: 7 });
    const r2 = await w0.prove(w2, randomTakerKey(), { outpoints: [op] });
    assert.equal(r2.body.check.source_mode, "holder_outpoints");
    assert.equal(r2.body.check.confirmations.lowest_counted, 7);
  } finally {
    await w0.close();
  }
});

test("IPv6 callers are counted per /64; IPv4 per address", () => {
  assert.equal(ipBucket("203.0.113.7"), "203.0.113.7");
  assert.equal(ipBucket("::ffff:203.0.113.7"), "203.0.113.7");
  const a = ipBucket("2001:db8:1:2:aaaa:bbbb:cccc:dddd");
  assert.equal(a, "2001:db8:1:2::/64");
  assert.equal(ipBucket("2001:0db8:0001:0002::1"), a);
  assert.equal(ipBucket("2001:db8:1:2::ffff%eth0"), a);
  assert.notEqual(ipBucket("2001:db8:1:3::1"), a);
  assert.equal(ipBucket("::1"), "0:0:0:0::/64");
});

test("the relay only reads from the node: any other RPC is refused before it is sent", async () => {
  const node = await startMockAuNode();
  try {
    const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
    for (const m of ["sendtoaddress", "dumpprivkey", "walletpassphrase", "stop", "importprivkey", "signrawtransaction"]) {
      await assert.rejects(rpc.call(m, []), /not allowed/);
    }
    assert.equal(Object.keys(node.state.calls).length, 0, "nothing reached the node");
    assert.throws(() => new AuRpcClient({ host: "203.0.113.5", port: 21080 }), /requires TLS/);
  } finally {
    await node.close();
  }
});

test("memory holds no plain IP or AU address, and nothing links the two", async () => {
  const w0 = await world();
  try {
    const w = makeWallet();
    w0.node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
    await w0.prove(w, randomTakerKey());
    const dump = JSON.stringify([...w0.relay.addressLimiter.hits.keys(), ...w0.relay.balanceCache.done.keys(), ...w0.relay.nodeRate.hits.keys()]);
    assert.ok(!dump.includes(w.address));
    assert.ok(!dump.includes("127.0.0.1"));
    const lim = new SlidingWindowLimiter({ limit: 1 });
    lim.allow("ip:198.51.100.9", 1);
    assert.ok(![...lim.hits.keys()].some((k) => k.includes("198.51.100.9")));
  } finally {
    await w0.close();
  }
});
