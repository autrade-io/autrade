// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// A linked wallet keeps working on up to 3 devices (browsers or installed
// apps): signing on a new device must not cancel the link on the others.
import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils.js";
import { AuRelay } from "../src/relay.js";
import { MAX_DEVICE_TOKENS, MemoryVouchStore, openSqliteVouchStore } from "../src/vouch-store.js";

const ADDR = "1AuTestFakeAddressForDevices";
const TK = bytesToHex(secp256k1.getPublicKey(hexToBytes("07".padStart(64, "0")), true));
const KEY = { kid: "relay-test", secretKeyHex: "22".repeat(32) };
const HASH_KEY = Buffer.alloc(32, 5);

function rpc() {
  const utxo = { txid: "b".repeat(64), vout: 0, value: "0.002" };
  return {
    async getBlockchainInfo() { return { chain: "main", blocks: 1000, bestblockhash: "e".repeat(64) }; },
    async scanTxOutsetStart() { return { success: true, unspents: [{ txid: utxo.txid, vout: 0, amount: utxo.value }] }; },
    async getTxOut() { return { confirmations: 50, value: utxo.value, scriptPubKey: { type: "pubkeyhash", address: ADDR } }; },
    async verifyMessage() { return true; }
  };
}

const makeRelay = (store, clock) =>
  new AuRelay({ rpc: rpc(), key: KEY, now: () => clock.t, vouchStore: store, options: { addressRequestsPerMinute: 10000, balanceCacheSec: 0 } });

const RID = "ab".repeat(32);
const BOX = Buffer.from("nonce+ciphertext+tag of the AU address, made by the app").toString("base64");

/** One device signs (optionally giving back the token it had, and a restore entry). */
async function sign(relay, clock, previousLinkToken = null, restore = {}) {
  clock.t += 5;
  const ch = relay.createChallenge({ address: ADDR, takerKey: TK });
  const out = await relay.attest({ challengeId: ch.challengeId, signature: "x".repeat(88), previousLinkToken, ...restore });
  assert.equal(out.linked, true);
  return out.linkToken;
}

/** True when this device's token still renews. */
async function works(relay, clock, token) {
  clock.t += 1;
  try {
    const out = await relay.renew({ address: ADDR, takerKey: TK, linkToken: token });
    return out.attestation.eligible === true;
  } catch (e) {
    assert.equal(e.code, "NOT_LINKED");
    return false;
  }
}

for (const kind of ["memory", "sqlite"]) {
  const newStore = async () => (kind === "memory" ? new MemoryVouchStore({ hashKey: HASH_KEY }) : openSqliteVouchStore({ path: ":memory:", hashKey: HASH_KEY }));

  test(`${kind}: signing on a second device keeps the first one working`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const computer = await sign(relay, clock);
    const phone = await sign(relay, clock);
    assert.notEqual(computer, phone);
    assert.equal(await works(relay, clock, computer), true, "computer");
    assert.equal(await works(relay, clock, phone), true, "phone");
    assert.equal(await works(relay, clock, "0".repeat(32)), false, "a token nobody was given");
  });

  test(`${kind}: up to ${MAX_DEVICE_TOKENS} devices; a fourth retires the oldest`, async () => {
    const clock = { t: 1_900_000_000 };
    const store = await newStore();
    const relay = makeRelay(store, clock);
    const t = [];
    for (let i = 0; i < 4; i++) t.push(await sign(relay, clock));
    assert.equal(MAX_DEVICE_TOKENS, 3);
    assert.equal(store.tokenCount({ address: ADDR, takerKey: TK }), 3);
    assert.equal(await works(relay, clock, t[0]), false, "oldest device signs again");
    for (const i of [1, 2, 3]) assert.equal(await works(relay, clock, t[i]), true, `device ${i}`);
  });

  test(`${kind}: a device that signs again gives back its old token`, async () => {
    const clock = { t: 1_900_000_000 };
    const store = await newStore();
    const relay = makeRelay(store, clock);
    const a = await sign(relay, clock);
    const b = await sign(relay, clock);
    // The computer signs three more times; each time it gives back its token.
    let a2 = a;
    for (let i = 0; i < 3; i++) a2 = await sign(relay, clock, a2);
    assert.equal(store.tokenCount({ address: ADDR, takerKey: TK }), 2);
    assert.equal(await works(relay, clock, a2), true, "computer, newest token");
    assert.equal(await works(relay, clock, a), false, "computer, old token");
    assert.equal(await works(relay, clock, b), true, "phone still works");
    // Giving back a token that is not this link's changes nothing.
    await sign(relay, clock, "f".repeat(32));
    assert.equal(await works(relay, clock, b), true, "phone still works");
  });

  test(`${kind}: unlink from one device ends the link on every device`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const a = await sign(relay, clock);
    const b = await sign(relay, clock);
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: TK, linkToken: "1".repeat(32) }), { unlinked: false });
    assert.equal(await works(relay, clock, a), true);
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: TK, linkToken: b }), { unlinked: true });
    assert.equal(await works(relay, clock, a), false);
    assert.equal(await works(relay, clock, b), false);
    // Signing again starts a new link with a fresh set of devices.
    const c = await sign(relay, clock);
    assert.equal(await works(relay, clock, c), true);
  });
}

for (const kind of ["memory", "sqlite"]) {
  const newStore = async () => (kind === "memory" ? new MemoryVouchStore({ hashKey: HASH_KEY }) : openSqliteVouchStore({ path: ":memory:", hashKey: HASH_KEY }));

  test(`${kind}: a wallet restored on a new device gets its link back without a new AU signature`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const computer = await sign(relay, clock, null, { restoreId: RID, restoreBox: BOX });
    const back = relay.restore({ takerKey: TK, restoreId: RID });
    assert.equal(back.links.length, 1);
    assert.equal(back.links[0].box, BOX, "the box comes back as it was sent");
    const phone = back.links[0].linkToken;
    assert.equal(await works(relay, clock, phone), true, "phone");
    assert.equal(await works(relay, clock, computer), true, "computer still works");
  });

  test(`${kind}: the taker key alone, a wrong restore id or a bad one gets nothing`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    await sign(relay, clock, null, { restoreId: RID, restoreBox: BOX });
    assert.deepEqual(relay.restore({ takerKey: TK, restoreId: "cd".repeat(32) }), { links: [] });
    const other = bytesToHex(secp256k1.getPublicKey(hexToBytes("09".padStart(64, "0")), true));
    assert.deepEqual(relay.restore({ takerKey: other, restoreId: RID }), { links: [] }, "another wallet with the same id");
    for (const bad of [null, "", "AB".repeat(32), "ab".repeat(31), "zz".repeat(32)]) {
      assert.throws(() => relay.restore({ takerKey: TK, restoreId: bad }), (e) => e.code === "BAD_RESTORE_ID");
    }
    assert.throws(() => relay.restore({ takerKey: "02xx", restoreId: RID }), (e) => e.code === "BAD_TAKER_KEY");
  });

  test(`${kind}: a malformed box is not stored`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    await sign(relay, clock, null, { restoreId: RID, restoreBox: "not base64 <script>" });
    await sign(relay, clock, null, { restoreId: RID, restoreBox: "A".repeat(400) });
    assert.deepEqual(relay.restore({ takerKey: TK, restoreId: RID }), { links: [] });
  });

  test(`${kind}: a link made before restore entries gets one from a device that renews`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const computer = await sign(relay, clock);
    assert.deepEqual(relay.restore({ takerKey: TK, restoreId: RID }), { links: [] }, "nothing yet");
    clock.t += 1;
    // A wrong token registers nothing.
    await assert.rejects(relay.renew({ address: ADDR, takerKey: TK, linkToken: "0".repeat(32), restoreId: RID, restoreBox: BOX }), (e) => e.code === "NOT_LINKED");
    assert.deepEqual(relay.restore({ takerKey: TK, restoreId: RID }), { links: [] });
    const out = await relay.renew({ address: ADDR, takerKey: TK, linkToken: computer, restoreId: RID, restoreBox: BOX });
    assert.equal(out.restoreSaved, true);
    const back = relay.restore({ takerKey: TK, restoreId: RID });
    assert.equal(back.links.length, 1);
    assert.equal(await works(relay, clock, back.links[0].linkToken), true);
  });

  test(`${kind}: computer, Android and iPhone all work; a fourth device retires the oldest`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const computer = await sign(relay, clock, null, { restoreId: RID, restoreBox: BOX });
    clock.t += 5;
    const android = relay.restore({ takerKey: TK, restoreId: RID }).links[0].linkToken;
    clock.t += 5;
    const iphone = relay.restore({ takerKey: TK, restoreId: RID }).links[0].linkToken;
    for (const [n, t] of [["computer", computer], ["android", android], ["iphone", iphone]]) assert.equal(await works(relay, clock, t), true, n);
    clock.t += 5;
    const fourth = relay.restore({ takerKey: TK, restoreId: RID }).links[0].linkToken;
    assert.equal(await works(relay, clock, computer), false, "oldest device retired");
    for (const t of [android, iphone, fourth]) assert.equal(await works(relay, clock, t), true);
  });

  test(`${kind}: after unlink a restore gets nothing`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = makeRelay(await newStore(), clock);
    const computer = await sign(relay, clock, null, { restoreId: RID, restoreBox: BOX });
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: TK, linkToken: computer }), { unlinked: true });
    assert.deepEqual(relay.restore({ takerKey: TK, restoreId: RID }), { links: [] });
  });

  test(`${kind}: restore requests are rate limited per wallet`, async () => {
    const clock = { t: 1_900_000_000 };
    const relay = new AuRelay({ rpc: rpc(), key: KEY, now: () => clock.t, vouchStore: await newStore(), options: { addressRequestsPerMinute: 3, balanceCacheSec: 0 } });
    for (let i = 0; i < 3; i++) relay.restore({ takerKey: TK, restoreId: RID });
    assert.throws(() => relay.restore({ takerKey: TK, restoreId: RID }), (e) => e.code === "ADDRESS_RATE_LIMITED");
  });
}

test("sqlite: devices survive a restart, and a token from the older version keeps working", async () => {
  const dir = mkdtempSync(join(tmpdir(), "devices-"));
  const path = join(dir, "r.db");
  const clock = { t: 1_900_000_000 };
  try {
    // A database as the older relay left it: one token, in links.token_hash.
    let store = await openSqliteVouchStore({ path, hashKey: HASH_KEY });
    let relay = makeRelay(store, clock);
    const old = await sign(relay, clock);
    store.db.exec("DELETE FROM link_tokens");
    assert.equal(store.tokenCount({ address: ADDR, takerKey: TK }), 0);
    assert.equal(await works(relay, clock, old), true, "read from links.token_hash");
    store.close();

    // Opening it again moves that token into link_tokens.
    store = await openSqliteVouchStore({ path, hashKey: HASH_KEY });
    relay = makeRelay(store, clock);
    assert.equal(store.tokenCount({ address: ADDR, takerKey: TK }), 1);
    const phone = await sign(relay, clock);
    store.close();

    store = await openSqliteVouchStore({ path, hashKey: HASH_KEY });
    relay = makeRelay(store, clock);
    assert.equal(await works(relay, clock, old), true, "computer after restart");
    assert.equal(await works(relay, clock, phone), true, "phone after restart");
    // An older relay reads links.token_hash only: it holds the newest token.
    const row = store.db.prepare("SELECT COUNT(*) AS n FROM links WHERE token_hash IS NOT NULL").get();
    assert.equal(Number(row.n), 1);
    // Restore entries survive a restart too.
    assert.equal(store.putRestore({ address: ADDR, takerKey: TK, restoreId: RID, box: BOX }), true);
    store.close();
    store = await openSqliteVouchStore({ path, hashKey: HASH_KEY });
    relay = makeRelay(store, clock);
    assert.equal(relay.restore({ takerKey: TK, restoreId: RID }).links.length, 1);
    const plain = JSON.stringify(store.db.prepare("SELECT * FROM link_restore").all());
    assert.equal(plain.includes(RID), false, "the restore id is stored only as a keyed hash");
    assert.equal(plain.includes(ADDR), false, "no AU address in the clear");
    // Only hashes are kept: no token in plain text anywhere.
    const dump = JSON.stringify(store.db.prepare("SELECT * FROM link_tokens").all());
    assert.equal(dump.includes(old), false);
    assert.equal(dump.includes(phone), false);
    store.close();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the server passes the old token of a device that signs again", async () => {
  const { readFileSync } = await import("node:fs");
  const src = readFileSync(new URL("../src/server.js", import.meta.url), "utf8");
  assert.ok(src.includes("previousLinkToken: body.previousLinkToken ?? null"));
  assert.ok(src.includes('"/v1/restore"'));
  assert.ok(src.includes("relay.restore({ takerKey: body.takerKey, restoreId: body.restoreId })"));
});

test("over HTTP: sign with a restore entry, restore on a new device, renew there", async () => {
  const { createRelayServer } = await import("../src/server.js");
  const clock = { t: 1_900_000_000 };
  const relay = makeRelay(new MemoryVouchStore({ hashKey: HASH_KEY }), clock);
  const server = createRelayServer(relay, { perMinute: 1000, checksPerMinute: 1000, challengesPerMinute: 1000 });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = async (path, body) => {
    const r = await fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
    return { status: r.status, json: await r.json() };
  };
  try {
    const ch = await post("/v1/challenge", { address: ADDR, takerKey: TK });
    const signed = await post("/v1/attest", { challengeId: ch.json.challengeId, signature: "x".repeat(88), restoreId: RID, restoreBox: BOX });
    assert.equal(signed.status, 200);
    assert.equal(signed.json.linked, true);
    const back = await post("/v1/restore", { takerKey: TK, restoreId: RID });
    assert.equal(back.status, 200);
    assert.equal(back.json.links.length, 1);
    assert.equal(back.json.links[0].box, BOX);
    clock.t += 1;
    const renewed = await post("/v1/renew", { address: ADDR, takerKey: TK, linkToken: back.json.links[0].linkToken, restoreId: RID, restoreBox: BOX });
    assert.equal(renewed.status, 200);
    assert.equal(renewed.json.result, "eligible");
    assert.equal(renewed.json.restoreSaved, true);
    const bad = await post("/v1/restore", { takerKey: TK, restoreId: "nope" });
    assert.equal(bad.status, 400);
    assert.equal(bad.json.error, "BAD_RESTORE_ID");
  } finally {
    await new Promise((r) => server.close(r));
  }
});
