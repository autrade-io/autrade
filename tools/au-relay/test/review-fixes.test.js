// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Scenarios from the Dec 24 logic review: link tokens, at most three linked
// wallets per AU address, a keyed auRef, one node scan at a time, dust, and
// the balance limit.
import test from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex, hexToBytes } from "@noble/hashes/utils.js";
import { AuRelay } from "../src/relay.js";
import { MemoryVouchStore, openSqliteVouchStore } from "../src/vouch-store.js";
import { createRelayServer } from "../src/server.js";

const ADDR = "1AuTestFakeAddressForReviewFixes2";
const OTHER = "13ZtherAddressabcdefghijkmnpqrs9";
const tk = (n) => bytesToHex(secp256k1.getPublicKey(hexToBytes((n + 1).toString(16).padStart(64, "0")), true));
const KEY = { kid: "relay-test", secretKeyHex: "11".repeat(32) };

/** Mock AU node with Bitcoin Core's rule: one scantxoutset at a time. */
function mockRpc({ utxos = [{ txid: "a".repeat(64), vout: 0, value: "0.002" }], scanMs = 0 } = {}) {
  let scanning = false;
  const calls = { scan: 0, gettxout: 0 };
  return {
    calls,
    async getBlockchainInfo() { return { chain: "main", blocks: 1000, bestblockhash: "f".repeat(64) }; },
    async scanTxOutsetStart() {
      calls.scan++;
      if (scanning) throw new Error("RPC error for scantxoutset: Scan already in progress, use action \"abort\" or \"status\"");
      scanning = true;
      await new Promise((r) => setTimeout(r, scanMs));
      scanning = false;
      return { success: true, unspents: utxos.map((u) => ({ txid: u.txid, vout: u.vout, amount: u.value })) };
    },
    async getTxOut(txid, vout) {
      calls.gettxout++;
      const u = utxos.find((x) => x.txid === txid && x.vout === vout);
      return u ? { confirmations: 50, value: u.value, scriptPubKey: { type: "pubkeyhash", address: u.address ?? ADDR } } : null;
    },
    async verifyMessage() { return true; }
  };
}
const relayWith = (opts = {}) => {
  const clock = { t: 1_900_000_000 };
  const relay = new AuRelay({ rpc: opts.rpc ?? mockRpc(), key: KEY, now: () => clock.t, vouchStore: opts.store ?? new MemoryVouchStore(), options: { addressRequestsPerMinute: 1000, ...opts.options } });
  return { relay, clock };
};
async function link(relay, takerKey, address = ADDR) {
  const ch = relay.createChallenge({ address, takerKey });
  return relay.attest({ challengeId: ch.challengeId, signature: "x".repeat(88) });
}

for (const kind of ["memory", "sqlite"]) {
  const newStore = async () => (kind === "memory" ? new MemoryVouchStore() : openSqliteVouchStore({ path: ":memory:", hashKey: Buffer.alloc(32, 7) }));

  test(`${kind}: unlink and renew need the link token from the signature`, async () => {
    const { relay } = relayWith({ store: await newStore() });
    const r = await link(relay, tk(1));
    assert.match(r.linkToken, /^[0-9a-f]{32}$/);
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: tk(1) }), { unlinked: false }, "no token");
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: tk(1), linkToken: "0".repeat(32) }), { unlinked: false }, "wrong token");
    await assert.rejects(relay.renew({ address: ADDR, takerKey: tk(1) }), /NOT_LINKED/);
    assert.equal((await relay.renew({ address: ADDR, takerKey: tk(1), linkToken: r.linkToken })).attestation.eligible, true);
    assert.deepEqual(relay.unlink({ address: ADDR, takerKey: tk(1), linkToken: r.linkToken }), { unlinked: true });
  });

  test(`${kind}: at most three wallets at once per AU address; a new signed link replaces the oldest`, async () => {
    const { relay, clock } = relayWith({ store: await newStore() });
    const tokens = [];
    for (let day = 0; day < 4; day++) {
      for (let i = 0; i < 3; i++) { clock.t += 1; tokens.push((await link(relay, tk(day * 3 + i))).linkToken); }
      clock.t += 86400 + 1;
    }
    let active = 0;
    for (let n = 0; n < 12; n++) {
      try { await relay.renew({ address: ADDR, takerKey: tk(n), linkToken: tokens[n] }); active++; } catch (e) { assert.equal(e.code, "NOT_LINKED"); }
    }
    assert.equal(active, 3);
    assert.equal((await relay.renew({ address: ADDR, takerKey: tk(11), linkToken: tokens[11] })).linked, true, "the newest stay");
  });
}

test("a link made before link tokens existed renews once without a token and gets one", async () => {
  const store = new MemoryVouchStore();
  const { relay } = relayWith({ store });
  store.addLink({ address: ADDR, takerKey: tk(1), nowSec: 1 }); // as the old relay stored it
  const r = await relay.renew({ address: ADDR, takerKey: tk(1) });
  assert.match(r.linkToken, /^[0-9a-f]{32}$/);
  await assert.rejects(relay.renew({ address: ADDR, takerKey: tk(1) }), /NOT_LINKED/, "from now on the token is needed");
});

test("auRef is keyed: a plain sha256 of the AU address does not match it, and it stays the same per address", async () => {
  const { relay } = relayWith();
  const a = (await link(relay, tk(1))).attestation.auRef;
  const b = (await link(relay, tk(2))).attestation.auRef;
  assert.equal(a, b);
  assert.notEqual(a, createHash("sha256").update(ADDR).digest("hex"));
});

test("two balance checks at the same moment both succeed: scans wait for each other", async () => {
  const rpc = mockRpc({ scanMs: 30 });
  const { relay } = relayWith({ rpc });
  const res = await Promise.allSettled([relay.balance({ address: ADDR }), relay.balance({ address: OTHER })]);
  assert.deepEqual(res.map((r) => r.status), ["fulfilled", "fulfilled"]);
  assert.equal(rpc.calls.scan, 2);
});

test("dust: 600 tiny outputs do not hide the real 0.001 AU, and a check stays at 100 node calls", async () => {
  const dust = Array.from({ length: 600 }, (_, i) => ({ txid: (i + 1).toString(16).padStart(64, "0"), vout: 0, value: "0.00000001" }));
  const rpc = mockRpc({ utxos: [...dust, { txid: "e".repeat(64), vout: 1, value: "0.001" }] });
  const { relay } = relayWith({ rpc });
  const b = await relay.balance({ address: ADDR });
  assert.equal(b.meets_minimum, true);
  assert.equal(rpc.calls.gettxout, 100);
});

test("the read-only balance has its own limit of 4 a minute per IP", async () => {
  const { relay } = relayWith();
  const server = createRelayServer(relay, { checksPerMinute: 100 });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const url = `http://127.0.0.1:${server.address().port}/v1/balance`;
  try {
    const codes = [];
    for (let i = 0; i < 5; i++) {
      const r = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ address: ADDR }) });
      codes.push(r.status);
    }
    assert.deepEqual(codes, [200, 200, 200, 200, 429]);
  } finally {
    await new Promise((r) => server.close(r));
  }
});
