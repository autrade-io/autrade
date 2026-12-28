// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, statSync, readFileSync, writeFileSync, chmodSync } from "node:fs";
import { createHash } from "node:crypto";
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

const legacyHashOf = (s) => createHash("sha256").update(`autrade-vouch:${s}`).digest("hex");

test("sqlite: hashes are keyed with a secret in its own file, not plain sha256", async () => {
  const dir = tmp();
  const path = join(dir, "relay.db");
  const taker = randomTakerKey();
  let s = await openSqliteVouchStore({ path });
  const keyFile = `${path}.hashkey`;
  assert.equal(statSync(keyFile).mode & 0o777, 0o600, "key file is mode 600");
  const key = readFileSync(keyFile, "utf8").trim();
  assert.match(key, /^[0-9a-f]{64}$/);
  assert.equal(s.tryRecord({ address: ADDR, takerKey: taker, limit: 3, nowSec: 5000 }), true);
  s.addLink({ address: ADDR, takerKey: taker, nowSec: 5000 });
  s.close();
  for (const f of ["relay.db", "relay.db-wal"]) {
    let raw = "";
    try { raw = readFileSync(join(dir, f), "latin1"); } catch { continue; }
    assert.ok(!raw.includes(legacyHashOf(ADDR)), `${f} must not hold the plain sha256 of the address`);
    assert.ok(!raw.includes(legacyHashOf(taker)), `${f} must not hold the plain sha256 of the taker key`);
    assert.ok(!raw.includes(key), `${f} must not hold the hash key`);
  }
  s = await openSqliteVouchStore({ path }); // restart: same key file, same hashes
  assert.equal(s.hasLink({ address: ADDR, takerKey: taker }), true);
  s.close();
  // Another key cannot find the link.
  s = await openSqliteVouchStore({ path, hashKey: Buffer.alloc(32, 7) });
  assert.equal(s.hasLink({ address: ADDR, takerKey: taker }), false);
  s.close();
  rmSync(dir, { recursive: true, force: true });
});

test("sqlite: a hash key file readable by others is refused", async () => {
  if (process.platform === "win32") return;
  const dir = tmp();
  const path = join(dir, "relay.db");
  writeFileSync(`${path}.hashkey`, "ab".repeat(32) + "\n", { mode: 0o644 });
  chmodSync(`${path}.hashkey`, 0o644);
  await assert.rejects(openSqliteVouchStore({ path }), /chmod 600/);
  rmSync(dir, { recursive: true, force: true });
});

test("sqlite: an older database with plain sha256 rows still works and moves to keyed hashes", async () => {
  const dir = tmp();
  const path = join(dir, "relay.db");
  const [t1, t2, t3, t4] = [randomTakerKey(), randomTakerKey(), randomTakerKey(), randomTakerKey()];
  // The schema and hashes of the previous version.
  const { DatabaseSync } = await import("node:sqlite");
  const old = new DatabaseSync(path);
  old.exec(`
    CREATE TABLE vouches (addr_hash TEXT NOT NULL, taker_hash TEXT NOT NULL, last_at INTEGER NOT NULL, PRIMARY KEY (addr_hash, taker_hash)) WITHOUT ROWID;
    CREATE INDEX vouches_last_at ON vouches (last_at);
    CREATE TABLE links (addr_hash TEXT NOT NULL, taker_hash TEXT NOT NULL, linked_at INTEGER NOT NULL, PRIMARY KEY (addr_hash, taker_hash)) WITHOUT ROWID;
  `);
  const ins = old.prepare("INSERT INTO vouches VALUES (?, ?, ?)");
  for (const t of [t1, t2]) ins.run(legacyHashOf(ADDR), legacyHashOf(t), 5000);
  old.prepare("INSERT INTO links VALUES (?, ?, ?)").run(legacyHashOf(ADDR), legacyHashOf(t1), 5000);
  old.prepare("INSERT INTO links VALUES (?, ?, ?)").run(legacyHashOf("AnotherAddr1234567890abcdefgh"), legacyHashOf(t2), 5000);
  old.close();
  chmodSync(path, 0o600);

  const s = await openSqliteVouchStore({ path });
  assert.deepEqual(s.legacyCounts(), { vouches: 2, links: 2 });
  // The two old vouches still count: one more new taker fits, then the limit.
  assert.equal(s.tryRecord({ address: ADDR, takerKey: t1, limit: 3, nowSec: 5010 }), true, "renewal of an old vouch");
  assert.equal(s.rowCount(), 2, "the old row of that pair was replaced, not added to");
  assert.equal(s.tryRecord({ address: ADDR, takerKey: t3, limit: 3, nowSec: 5010 }), true);
  assert.equal(s.tryRecord({ address: ADDR, takerKey: t4, limit: 3, nowSec: 5010 }), false, "t2's old vouch still counts");
  // An old link is found and moved to the keyed hash.
  assert.equal(s.hasLink({ address: ADDR, takerKey: t1 }), true);
  assert.deepEqual(s.legacyCounts(), { vouches: 1, links: 1 });
  assert.equal(s.hasLink({ address: ADDR, takerKey: t1 }), true, "found again under the keyed hash");
  // Old links that were never used again can be dropped.
  assert.equal(s.dropLegacyLinks(), 1);
  assert.equal(s.hasLink({ address: "AnotherAddr1234567890abcdefgh", takerKey: t2 }), false);
  assert.equal(s.removeLink({ address: ADDR, takerKey: t1 }), true);
  assert.equal(s.hasLink({ address: ADDR, takerKey: t1 }), false);
  s.close();
  rmSync(dir, { recursive: true, force: true });
});
