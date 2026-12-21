import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, statSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { MemoryVouchStore, openSqliteVouchStore } from "../src/vouch-store.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay } from "../src/relay.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";

const ADDR = "AXyZ1234567890abcdefghijkLMNpqr";
const tmp = () => mkdtempSync(join(tmpdir(), "vouch-"));

async function stores(dir) {
  return [["memory", new MemoryVouchStore()], ["sqlite", await openSqliteVouchStore({ path: join(dir, "v.db") })]];
}

test("both stores: 3 taker keys per address, renewals allowed, the window rolls", async () => {
  const dir = tmp();
  for (const [name, s] of await stores(dir)) {
    const t = [randomTakerKey(), randomTakerKey(), randomTakerKey(), randomTakerKey()];
    const now = 1_000_000;
    for (let i = 0; i < 3; i++) assert.equal(s.tryRecord({ address: ADDR, takerKey: t[i], limit: 3, nowSec: now + i }), true, name);
    assert.equal(s.wouldAllow({ address: ADDR, takerKey: t[3], limit: 3, nowSec: now + 10 }), false, name);
    assert.equal(s.tryRecord({ address: ADDR, takerKey: t[3], limit: 3, nowSec: now + 10 }), false, name);
    assert.equal(s.tryRecord({ address: ADDR, takerKey: t[0], limit: 3, nowSec: now + 10 }), true, `${name}: renewal`);
    assert.equal(s.tryRecord({ address: "AnotherAddr1234567890abcdefgh", takerKey: t[3], limit: 3, nowSec: now + 10 }), true, `${name}: other address`);
    // t[1] was recorded at now+1, so it leaves the window at now+1+86400.
    assert.equal(s.tryRecord({ address: ADDR, takerKey: t[3], limit: 3, nowSec: now + 86400 }), false, name);
    assert.equal(s.tryRecord({ address: ADDR, takerKey: t[3], limit: 3, nowSec: now + 86401 }), true, name);
    s.close();
  }
  rmSync(dir, { recursive: true, force: true });
});

test("sqlite: the limit survives a restart, old rows are deleted, only hashes are stored", async () => {
  const dir = tmp();
  const path = join(dir, "relay.db");
  const takers = [randomTakerKey(), randomTakerKey(), randomTakerKey()];
  let s = await openSqliteVouchStore({ path });
  assert.equal(statSync(path).mode & 0o777, 0o600);
  for (const t of takers) assert.equal(s.tryRecord({ address: ADDR, takerKey: t, limit: 3, nowSec: 5000 }), true);
  s.close();

  s = await openSqliteVouchStore({ path }); // restart
  assert.equal(s.tryRecord({ address: ADDR, takerKey: randomTakerKey(), limit: 3, nowSec: 5001 }), false);
  assert.equal(s.rowCount(), 3);
  s.close();
  for (const f of ["relay.db", "relay.db-wal"]) {
    let raw = "";
    try { raw = readFileSync(join(dir, f), "latin1"); } catch { continue; }
    assert.ok(!raw.includes(ADDR), `${f} must not hold the AU address`);
    for (const t of takers) assert.ok(!raw.includes(t), `${f} must not hold the taker key`);
  }

  s = await openSqliteVouchStore({ path });
  assert.equal(s.tryRecord({ address: "AnotherAddr1234567890abcdefgh", takerKey: takers[0], limit: 3, nowSec: 5000 + 86400 }), true);
  assert.equal(s.rowCount(), 1, "rows older than 24 hours are deleted");
  s.close();
  rmSync(dir, { recursive: true, force: true });
});

test("relay with sqlite: a restarted relay still refuses a 4th taker key for the same AU address", async () => {
  const dir = tmp();
  const node = await startMockAuNode();
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  const key = { kid: "t", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) };
  const clock = { t: 1_800_000_000 };
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
  const prove = async (relay, takerKey) => {
    const c = relay.createChallenge({ address: w.address, takerKey });
    return relay.attest({ challengeId: c.challengeId, signature: w.signMessage(c.message) });
  };
  try {
    let store = await openSqliteVouchStore({ path: join(dir, "relay.db") });
    let relay = new AuRelay({ rpc, key, vouchStore: store, now: () => clock.t });
    for (let i = 0; i < 3; i++) assert.equal((await prove(relay, randomTakerKey())).attestation.eligible, true);
    store.close();

    store = await openSqliteVouchStore({ path: join(dir, "relay.db") });
    relay = new AuRelay({ rpc, key, vouchStore: store, now: () => clock.t + 60 });
    await assert.rejects(prove(relay, randomTakerKey()), (e) => e.code === "ADDRESS_VOUCH_LIMIT" && e.status === 429);
    store.close();
  } finally {
    await node.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("relay: two requests racing for the last slot cannot both get it", async () => {
  const node = await startMockAuNode();
  const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
  const store = await openSqliteVouchStore({ path: ":memory:" });
  const relay = new AuRelay({ rpc, key: { kid: "t", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) }, vouchStore: store });
  const w = makeWallet();
  node.addUtxo({ address: w.address, amount: "1", confirmations: 10 });
  try {
    const go = (tk) => {
      const c = relay.createChallenge({ address: w.address, takerKey: tk });
      return relay.attest({ challengeId: c.challengeId, signature: w.signMessage(c.message) });
    };
    await go(randomTakerKey());
    await go(randomTakerKey());
    const results = await Promise.allSettled([go(randomTakerKey()), go(randomTakerKey())]);
    assert.deepEqual(results.map((r) => r.status).sort(), ["fulfilled", "rejected"]);
  } finally {
    store.close();
    await node.close();
  }
});
