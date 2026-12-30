// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Fix from the Dec 30 outside review: behind nginx on the same machine,
// each customer is counted by their own address (X-Real-IP), not all of
// them together as 127.0.0.1.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { base58check } from "../src/btc-watch.js";
import { AuSale } from "../src/sale.js";
import { SaleStore } from "../src/store.js";
import { clientIp, createSaleServer, ipBucket } from "../src/server.js";
import { mockAuWallet, mockChain, testVpub } from "./fixtures/mocks.js";

/** A sale server on 127.0.0.1, as behind nginx on btc1. */
async function withServer(serverOpts, fn) {
  const store = new SaleStore();
  const sale = new AuSale({ store, btc: mockChain(), auWallet: mockAuWallet(), xpub: testVpub(), options: { saleOpen: true, sendMode: "dry_run", btcNetwork: "test" } });
  sale.btcTip = 0;
  const server = createSaleServer(sale, { ordersPerHour: 2, ...serverOpts });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try { await fn(base); } finally { await new Promise((r) => server.close(r)); }
}
/** POSTs a new order as the customer at realIp (undefined: no header). */
const order = (base, realIp) => fetch(base + "/v1/orders", {
  method: "POST",
  headers: { "Content-Type": "application/json", ...(realIp ? { "X-Real-IP": realIp } : {}) },
  body: JSON.stringify({ auAddress: base58check(Uint8Array.from([0, ...randomBytes(20)])) })
}).then((r) => r.status);

test("claim 8: behind the proxy, customers from different addresses each get their own order limit", async () => {
  await withServer({ trustProxy: true }, async (base) => {
    assert.equal(await order(base, "203.0.113.1"), 200);
    assert.equal(await order(base, "203.0.113.1"), 200);
    assert.equal(await order(base, "203.0.113.1"), 429);
    // before the fix this was 429: all customers shared one limit
    assert.equal(await order(base, "203.0.113.2"), 200);
    assert.equal(await order(base, "2001:db8:5:6::1"), 200);
  });
});

test("claim 8: one IPv6 /64 still counts as one customer, also in its short forms", async () => {
  await withServer({ trustProxy: true }, async (base) => {
    assert.equal(await order(base, "2001:db8::1"), 200);
    assert.equal(await order(base, "2001:db8:0:0:ffff::2"), 200);
    assert.equal(await order(base, "2001:db8:0:0::3"), 429);
  });
  assert.equal(ipBucket("2001:db8::1"), "2001:db8:0:0::/64");
  assert.equal(ipBucket("2001:DB8:0:0:1::"), "2001:db8:0:0::/64");
});

test("claim 8: without trustProxy the header is ignored, and junk headers fall back to the socket address", async () => {
  await withServer({ trustProxy: false }, async (base) => {
    assert.equal(await order(base, "203.0.113.1"), 200);
    assert.equal(await order(base, "203.0.113.2"), 200);
    assert.equal(await order(base, "203.0.113.3"), 429);
  });
  const req = (sock, h) => ({ socket: { remoteAddress: sock }, headers: h === undefined ? {} : { "x-real-ip": h } });
  assert.equal(clientIp(req("127.0.0.1", "203.0.113.9"), true), "203.0.113.9");
  assert.equal(clientIp(req("127.0.0.1", "not an ip; rm -rf"), true), "127.0.0.1");
  assert.equal(clientIp(req("127.0.0.1"), true), "127.0.0.1");
  // a request that does not come from this machine is never counted by the header
  assert.equal(clientIp(req("198.51.100.7", "203.0.113.9"), true), "198.51.100.7");
});
