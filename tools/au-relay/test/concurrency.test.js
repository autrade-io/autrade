// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Dec 24 outside review: parallel requests for one AU address. The relay is
// single-threaded, but attest() and renew() wait for the AU node, so other
// requests for the same address can run in between.
import test from "node:test";
import assert from "node:assert/strict";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils.js";
import { AuRelay } from "../src/relay.js";
import { MemoryVouchStore, openSqliteVouchStore } from "../src/vouch-store.js";

const ADDR = "1AuTestFakeAddressForConcurrency";
const tk = (n) => bytesToHex(secp256k1.getPublicKey(hexToBytes((n + 1).toString(16).padStart(64, "0")), true));
const KEY = { kid: "relay-test", secretKeyHex: "11".repeat(32) };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Mock AU node whose answers take `ms` milliseconds. */
function slowRpc(ms = 15) {
  const utxo = { txid: "a".repeat(64), vout: 0, value: "0.002" };
  return {
    async getBlockchainInfo() { return { chain: "main", blocks: 1000, bestblockhash: "f".repeat(64) }; },
    async scanTxOutsetStart() { await sleep(ms); return { success: true, unspents: [{ txid: utxo.txid, vout: 0, amount: utxo.value }] }; },
    async getTxOut() { await sleep(ms); return { confirmations: 50, value: utxo.value, scriptPubKey: { type: "pubkeyhash", address: ADDR } }; },
    async verifyMessage() { await sleep(ms); return true; }
  };
}

for (const kind of ["memory", "sqlite"]) {
  const newStore = async () => (kind === "memory" ? new MemoryVouchStore() : openSqliteVouchStore({ path: ":memory:", hashKey: Buffer.alloc(32, 9) }));
  const setup = async () => {
    const clock = { t: 1_900_000_000 };
    // No balance cache, so every request really waits for the node.
    const relay = new AuRelay({ rpc: slowRpc(), key: KEY, now: () => clock.t, vouchStore: await newStore(), options: { addressRequestsPerMinute: 10000, balanceCacheSec: 0 } });
    const link = (n) => {
      const ch = relay.createChallenge({ address: ADDR, takerKey: tk(n) });
      return relay.attest({ challengeId: ch.challengeId, signature: "x".repeat(88) });
    };
    /** Taker numbers in `range` whose link still renews with its token. */
    const active = async (tokens) => {
      const out = [];
      for (const [n, t] of Object.entries(tokens)) {
        try { await relay.renew({ address: ADDR, takerKey: tk(Number(n)), linkToken: t }); out.push(Number(n)); } catch (e) { assert.equal(e.code, "NOT_LINKED"); }
      }
      return out;
    };
    return { relay, clock, link, active };
  };

  test(`${kind}: five parallel signatures for new wallets: three link, two hit the daily limit`, async () => {
    const { link, active } = await setup();
    const res = await Promise.allSettled([0, 1, 2, 3, 4].map(link));
    const ok = res.filter((r) => r.status === "fulfilled");
    const limited = res.filter((r) => r.status === "rejected" && r.reason.code === "ADDRESS_VOUCH_LIMIT");
    assert.equal(ok.length, 3);
    assert.equal(limited.length, 2);
    const tokens = {};
    res.forEach((r, i) => { if (r.status === "fulfilled") tokens[i] = r.value.linkToken; });
    assert.equal((await active(tokens)).length, 3);
  });

  test(`${kind}: two parallel renewals of one link both succeed and change nothing`, async () => {
    const { relay, link, active } = await setup();
    const tokens = {};
    for (const n of [0, 1, 2]) tokens[n] = (await link(n)).linkToken;
    const res = await Promise.all([0, 0].map((n) => relay.renew({ address: ADDR, takerKey: tk(n), linkToken: tokens[n] })));
    assert.deepEqual(res.map((r) => r.linked), [true, true]);
    assert.ok(res.every((r) => r.linkToken === undefined), "a linked pair keeps its token");
    assert.deepEqual((await active(tokens)).sort(), [0, 1, 2]);
  });

  test(`${kind}: renewals of every link while new wallets sign never leave more than three links`, async () => {
    const { relay, clock, link, active } = await setup();
    const tokens = {};
    for (const n of [0, 1, 2]) tokens[n] = (await link(n)).linkToken;
    clock.t += 86400 + 1; // a new day: three more new wallets may sign
    const res = await Promise.allSettled([
      ...[0, 1, 2].map((n) => relay.renew({ address: ADDR, takerKey: tk(n), linkToken: tokens[n] })),
      ...[3, 4, 5].map(link)
    ]);
    res.slice(3).forEach((r, i) => { if (r.status === "fulfilled") tokens[i + 3] = r.value.linkToken; });
    const now = await active(tokens);
    assert.ok(now.length <= 3, `active links: ${now}`);
    assert.deepEqual(now.sort(), [3, 4, 5], "the three new links replaced the old ones");
  });

  test(`${kind}: unlinking does not give back a daily slot, and signing again does not get around it`, async () => {
    const { relay, clock, link } = await setup();
    const t = {};
    for (const n of [0, 1, 2]) t[n] = (await link(n)).linkToken;
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: tk(0), linkToken: t[0] }), { unlinked: true });
    await assert.rejects(link(3), /ADDRESS_VOUCH_LIMIT/, "a fourth new wallet the same day");
    // The unlinked wallet may link again: it is one of today's three.
    assert.equal((await link(0)).linked, true);
    await assert.rejects(link(4), /ADDRESS_VOUCH_LIMIT/);
    // Unlink and sign again, many times: still no room for a new wallet.
    for (let i = 0; i < 3; i++) {
      const again = await link(1);
      relay.unlink({ address: ADDR, takerKey: tk(1), linkToken: again.linkToken });
    }
    await assert.rejects(link(5), /ADDRESS_VOUCH_LIMIT/);
    clock.t += 86400 + 1;
    assert.equal((await link(5)).linked, true, "the next day there is room again");
  });
}

test("a link from before link tokens, renewed while a new wallet signs, does not make a fourth link", async () => {
  let slow = 1;
  const rpc = {
    async getBlockchainInfo() { return { chain: "main", blocks: 1000, bestblockhash: "f".repeat(64) }; },
    async scanTxOutsetStart() { await sleep(slow); return { success: true, unspents: [{ txid: "a".repeat(64), vout: 0, amount: "0.002" }] }; },
    async getTxOut() { await sleep(slow); return { confirmations: 50, value: "0.002", scriptPubKey: { type: "pubkeyhash", address: ADDR } }; },
    async verifyMessage() { await sleep(1); return true; }
  };
  const store = new MemoryVouchStore();
  const clock = { t: 1_900_000_000 };
  const relay = new AuRelay({ rpc, key: KEY, now: () => clock.t, vouchStore: store, options: { addressRequestsPerMinute: 10000, balanceCacheSec: 0 } });
  const link = (n, outpoints) => {
    const ch = relay.createChallenge({ address: ADDR, takerKey: tk(n) });
    return relay.attest({ challengeId: ch.challengeId, signature: "x".repeat(88), ...(outpoints ? { outpoints } : {}) });
  };
  store.addLink({ address: ADDR, takerKey: tk(0), nowSec: clock.t - 100 }); // as the old relay stored it
  clock.t += 86400 + 1;
  await link(1); clock.t += 1; await link(2); clock.t += 1;
  slow = 40;
  const late = relay.renew({ address: ADDR, takerKey: tk(0) });
  await sleep(5);
  slow = 1;
  await link(3, [{ txid: "a".repeat(64), vout: 0 }]);
  await assert.rejects(late, { code: "NOT_LINKED" });
  assert.equal(store.links.size, 3);
  assert.equal(store.hasLink({ address: ADDR, takerKey: tk(0) }), false);
});

test("a wallet that signs again while its link is being replaced counts as a new link for the day", async () => {
  let slow = 1;
  const rpc = {
    async getBlockchainInfo() { return { chain: "main", blocks: 1000, bestblockhash: "f".repeat(64) }; },
    async scanTxOutsetStart() { await sleep(slow); return { success: true, unspents: [{ txid: "a".repeat(64), vout: 0, amount: "0.002" }] }; },
    async getTxOut() { await sleep(slow); return { confirmations: 50, value: "0.002", scriptPubKey: { type: "pubkeyhash", address: ADDR } }; },
    async verifyMessage() { await sleep(1); return true; }
  };
  const store = new MemoryVouchStore();
  const clock = { t: 1_900_000_000 };
  const relay = new AuRelay({ rpc, key: KEY, now: () => clock.t, vouchStore: store, options: { addressRequestsPerMinute: 10000, balanceCacheSec: 0 } });
  const link = (n, outpoints) => {
    const ch = relay.createChallenge({ address: ADDR, takerKey: tk(n) });
    return relay.attest({ challengeId: ch.challengeId, signature: "x".repeat(88), ...(outpoints ? { outpoints } : {}) });
  };
  await link(0); clock.t += 1; await link(1); clock.t += 1; await link(2);
  clock.t += 86400 + 1;
  slow = 40;
  const again = link(0); // already linked when it starts
  await sleep(5);
  slow = 1;
  await link(3, [{ txid: "a".repeat(64), vout: 0 }]); // replaces the oldest link, wallet 0
  assert.equal((await again).linked, true);
  assert.ok(store.links.size <= 3);
  clock.t += 1;
  assert.equal((await link(4)).linked, true); // the third new key today
  await assert.rejects(link(5), { code: "ADDRESS_VOUCH_LIMIT" });
});
