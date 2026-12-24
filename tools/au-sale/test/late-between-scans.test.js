// Dec 24 outside review: a late payment that the service first sees between
// two scan rounds.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { base58check } from "../src/btc-watch.js";
import { AuSale } from "../src/sale.js";
import { SaleStore, STATES } from "../src/store.js";
import { mockAuWallet, mockChain, testVpub } from "./fixtures/mocks.js";

const VPUB = testVpub();
const auAddr = () => base58check(Uint8Array.from([0, ...randomBytes(20)]));
const LATE_AFTER = 3600 + 1800; // order lifetime + grace

function setup() {
  const store = new SaleStore();
  const chain = mockChain();
  chain.addrOfScriptHash = (sh) => store.all().find((o) => o.scriptHash === sh)?.btcAddress;
  const clock = { t: 1_800_000_000 };
  const wallet = mockAuWallet();
  const sale = new AuSale({ store, btc: chain, auWallet: wallet, xpub: VPUB, options: { saleOpen: true, sendMode: "live", btcNetwork: "test" }, now: () => clock.t, log: () => {} });
  sale.btcTip = 0;
  return { sale, chain, clock, wallet };
}

test("paid inside the time but first seen by a round after it: needs review (LATE_PAYMENT), no AU", async () => {
  const { sale, chain, clock, wallet } = setup();
  const o = sale.createOrder({ auAddress: auAddr() });
  clock.t += LATE_AFTER - 10;
  await sale.tick(); // the last round inside the time sees nothing yet
  assert.equal(sale.getOrder(o.orderId).state, STATES.awaiting);
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 3 });
  clock.t += 30; // the next round is already past the limit
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.review);
  assert.equal(sale.getOrder(o.orderId).reason, "LATE_PAYMENT");
  assert.equal(wallet.sends.length, 0);
});

test("paid inside the time and seen in time, confirmed only after it: AU goes out", async () => {
  const { sale, chain, clock, wallet } = setup();
  const o = sale.createOrder({ auAddress: auAddr() });
  clock.t += LATE_AFTER - 10;
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 0 });
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.seen);
  chain.mine(3);
  clock.t += 600;
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.delivered);
  assert.equal(wallet.sends.length, 1);
});

test("a payment that arrives after the order already expired also goes to review", { todo: "found Dec 24: an expired order is not checked again, so this payment would wait unnoticed" }, async () => {
  const { sale, chain, clock, wallet } = setup();
  const o = sale.createOrder({ auAddress: auAddr() });
  clock.t += LATE_AFTER + 1;
  await sale.tick(); // nothing came: expired
  assert.equal(sale.getOrder(o.orderId).state, STATES.expired);
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 3 });
  clock.t += 30;
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.review);
  assert.equal(sale.getOrder(o.orderId).reason, "LATE_PAYMENT");
  assert.equal(wallet.sends.length, 0);
});
