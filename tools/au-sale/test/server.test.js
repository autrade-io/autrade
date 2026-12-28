// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { base58check } from "../src/btc-watch.js";
import { AuSale } from "../src/sale.js";
import { SaleStore } from "../src/store.js";
import { createSaleServer, ipBucket } from "../src/server.js";
import { mockAuWallet, mockChain, testVpub } from "./fixtures/mocks.js";

async function withServer(opts, fn) {
  const store = new SaleStore();
  const chain = mockChain();
  const sale = new AuSale({ store, btc: chain, auWallet: mockAuWallet(), xpub: testVpub(), options: { saleOpen: true, sendMode: "dry_run", btcNetwork: "test", ...opts.sale } });
  sale.btcTip = 0;
  const server = createSaleServer(sale, { allowedOrigins: ["http://localhost:8080"], ...opts.server });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try { await fn({ base, sale }); } finally { await new Promise((r) => server.close(r)); }
}
const post = (base, path, body, headers = {}) => fetch(base + path, { method: "POST", headers: { "Content-Type": "application/json", ...headers }, body: JSON.stringify(body) });
const au = () => base58check(Uint8Array.from([0, ...randomBytes(20)]));

test("sale status, order, order by id, CORS only for allowed origins", async () => {
  await withServer({}, async ({ base }) => {
    let r = await fetch(base + "/v1/sale");
    const s = await r.json();
    assert.equal(s.open, true);
    assert.deepEqual(s.offer, { pay_btc: "0.00100000", get_au: "0.001" });
    assert.equal(s.rules.refunds, "none_automatic");
    r = await post(base, "/v1/orders", { auAddress: au() }, { Origin: "http://localhost:8080" });
    assert.equal(r.headers.get("access-control-allow-origin"), "http://localhost:8080");
    const o = await r.json();
    r = await fetch(`${base}/v1/orders/${o.orderId}`, { headers: { Origin: "https://evil.example" } });
    assert.equal(r.headers.get("access-control-allow-origin"), null);
    assert.equal((await r.json()).pay.btc_address, o.pay.btc_address);
    assert.equal((await fetch(`${base}/v1/orders/ord_000000000000000000000000`)).status, 404);
  });
});

test("closed sale answers 503 SALE_NOT_OPEN; junk is refused", async () => {
  await withServer({ sale: { saleOpen: false } }, async ({ base }) => {
    const r = await post(base, "/v1/orders", { auAddress: au() });
    assert.equal(r.status, 503);
    assert.equal((await r.json()).error, "SALE_NOT_OPEN");
  });
  await withServer({}, async ({ base }) => {
    assert.equal((await post(base, "/v1/orders", { auAddress: "x" })).status, 400);
    const bad = await fetch(base + "/v1/orders", { method: "POST", headers: { "Content-Type": "application/json" }, body: "[1]" });
    assert.equal((await bad.json()).error, "BAD_JSON");
    const big = await fetch(base + "/v1/orders", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ auAddress: "x".repeat(5000) }) });
    assert.equal(big.status, 413);
  });
});

test("orders per IP per hour are limited", async () => {
  await withServer({ server: { ordersPerHour: 2 } }, async ({ base }) => {
    assert.equal((await post(base, "/v1/orders", { auAddress: au() })).status, 200);
    assert.equal((await post(base, "/v1/orders", { auAddress: au() })).status, 200);
    const r = await post(base, "/v1/orders", { auAddress: au() });
    assert.equal(r.status, 429);
    assert.equal(r.headers.get("retry-after"), "60");
  });
  assert.equal(ipBucket("2001:db8:1:2:3:4:5:6"), "2001:db8:1:2::/64");
  assert.equal(ipBucket("::ffff:10.0.0.1"), "10.0.0.1");
});
