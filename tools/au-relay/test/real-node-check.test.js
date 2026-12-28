// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The real-node check script, run against the mock node (no user input).
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { probe, proveOnce, readConf } from "../scripts/real-node-check.js";
import { startMockAuNode } from "./fixtures/au-node-mock.js";
import { makeWallet, randomTakerKey } from "./fixtures/au-wallet.js";

for (const legacy of [false, true]) {
  test(`probe and full proof (${legacy ? "node without scantxoutset" : "modern node"})`, async () => {
    const node = await startMockAuNode({ legacy });
    try {
      const rpc = new AuRpcClient({ host: "127.0.0.1", port: node.port, user: node.user, pass: node.pass });
      const p = await probe(rpc);
      assert.equal(p.chain, "main");
      assert.equal(p.commands.verifymessage, true);
      assert.equal(p.commands.scantxoutset, !legacy);
      const w = makeWallet();
      node.addUtxo({ address: w.address, amount: "0.01", confirmations: 10 });
      const logs = [];
      const r = await proveOnce({ rpc, address: w.address, takerKey: randomTakerKey(), sign: async (m) => w.signMessage(m), log: (x) => logs.push(x) });
      assert.deepEqual({ eligible: r.eligible, verify: r.verify }, { eligible: true, verify: "OK" });
      assert.equal(logs.length, legacy ? 1 : 0);
      assert.ok(!JSON.stringify(r).includes(w.address));
    } finally {
      await node.close();
    }
  });
}

test("reads rpcuser, rpcpassword and rpcport from aurumcoin.conf", () => {
  const dir = mkdtempSync(join(tmpdir(), "auconf-"));
  const f = join(dir, "aurumcoin.conf");
  writeFileSync(f, "# comment\r\nrpcuser=u\r\nrpcpassword=p=x\r\nrpcport=21080\r\n");
  assert.deepEqual(readConf(f), { rpcuser: "u", rpcpassword: "p=x", rpcport: "21080" });
  assert.deepEqual(readConf(join(dir, "missing.conf")), {});
  rmSync(dir, { recursive: true, force: true });
});
