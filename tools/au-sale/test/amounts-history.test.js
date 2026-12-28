// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { AuWalletRpc, ExactAmount, encodeRequest } from "../src/au-wallet-rpc.js";
import { paymentsTo } from "../src/electrum.js";

test("AU amounts go into the request with their exact digits", () => {
  const body = encodeRequest(1, "sendtoaddress", ["1AuAddr", new ExactAmount("0.001"), "c", "", false]);
  assert.equal(body, '{"jsonrpc":"1.0","id":1,"method":"sendtoaddress","params":["1AuAddr",0.001,"c","",false]}');
  assert.match(encodeRequest(2, "sendtoaddress", ["a", new ExactAmount("0.00000001")]), /\["a",0\.00000001\]/);
  assert.match(encodeRequest(3, "sendtoaddress", ["a", new ExactAmount("12.34567891")]), /\["a",12\.34567891\]/);
  for (const bad of ["0", "0.000000001", "-1", "1e-3", "abc", "", "01.5", "0.00000000"]) {
    assert.throws(() => new ExactAmount(bad), /Bad AU amount/, bad);
  }
});

test("AuWalletRpc.send puts the exact amount on the wire", async () => {
  let seen = null;
  const server = http.createServer((req, res) => {
    let b = "";
    req.on("data", (c) => (b += c));
    req.on("end", () => {
      seen = b;
      const { id } = JSON.parse(b);
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ result: "ab".repeat(32), error: null, id }));
    });
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  try {
    const w = new AuWalletRpc({ host: "127.0.0.1", port: server.address().port, user: "u", pass: "p" });
    assert.equal(await w.send("1AuAddr", "0.001", "autrade-sale ord_x"), "ab".repeat(32));
    assert.match(seen, /"params":\["1AuAddr",0\.001,"autrade-sale ord_x","",false\]/);
  } finally {
    await new Promise((r) => server.close(r));
  }
});

/** A backend with many transactions to one address, the last ones with many inputs. */
function busyBackend(address, count, inputs) {
  const txs = new Map();
  for (let p = 0; p < inputs; p++) txs.set(`prev${p}`, { vout: [{ value: 1, scriptPubKey: { address: `payer${p}` } }] });
  const hist = [];
  for (let i = 0; i < count; i++) {
    const vin = i === count - 1 ? Array.from({ length: inputs }, (_, p) => ({ txid: `prev${p}`, vout: 0 })) : [{ txid: "prev0", vout: 0 }];
    txs.set(`pay${i}`, { vin, vout: [{ value: 0.00001, scriptPubKey: { address } }] });
    hist.push({ tx_hash: `pay${i}`, height: 100 });
  }
  return {
    async tipHeight() { return 101; },
    async history() { return hist; },
    async transaction(id) { return txs.get(id); }
  };
}

test("paymentsTo reads every payment and every paying input", async () => {
  const pays = await paymentsTo(busyBackend("tb1qdeposit", 25, 60), { address: "tb1qdeposit", scriptHash: "x" });
  assert.equal(pays.length, 25, "all 25 payments, not the first 20");
  assert.equal(pays.reduce((s, p) => s + p.sats, 0n), 25n * 1000n);
  assert.equal(pays[24].payerAddresses.length, 60, "all 60 inputs, not the first 50");
  assert.ok(pays[24].payerAddresses.includes("payer59"));
  assert.equal(pays[0].confirmations, 2);
});
