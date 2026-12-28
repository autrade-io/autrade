// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { AuSale, DEFAULTS } from "../src/sale.js";
import { SaleStore, STATES } from "../src/store.js";
import { mockChain, testVpub } from "./fixtures/mocks.js";

const YEAR = 365.25 * 86400;
const NOW = 2_050_000_000;

/** Adds an order in [state], last changed at [at]. */
function add(store, i, state, at) {
  store.insert({
    id: `ord_${i}`, auAddress: `au_${i}`, btcIndex: store.nextIndex(), btcAddress: `bc_${i}`, scriptHash: `sh_${i}`,
    priceSats: 100000, auAmount: "0.001", createdAt: at, expiresAt: at + 3600, btcTipAtCreate: 0
  });
  if (state !== STATES.awaiting) store.update(`ord_${i}`, { state }, at);
}

test("sale records are kept 7 years by default, checked once a day", () => {
  assert.equal(DEFAULTS.recordKeepSec, 7 * YEAR);
  assert.equal(DEFAULTS.recordCheckEverySec, 86400);
});

test("only finished orders older than the cutoff are deleted", () => {
  const store = new SaleStore();
  const old = NOW - 8 * YEAR;
  add(store, 1, STATES.delivered, old);
  add(store, 2, STATES.expired, old);
  add(store, 3, STATES.review, old);      // waits for a person: kept
  add(store, 4, STATES.paid, old);        // AU not sent yet: kept
  add(store, 5, STATES.awaiting, old);    // still open in the books: kept
  add(store, 6, STATES.delivered, NOW - 6 * YEAR); // younger than 7 years: kept
  const n = store.deleteFinishedBefore(NOW - 7 * YEAR);
  assert.equal(n, 2);
  assert.deepEqual(store.all().map((o) => o.id).sort(), ["ord_3", "ord_4", "ord_5", "ord_6"]);
});

test("a deposit address index is never given out again after a delete", () => {
  const store = new SaleStore();
  const old = NOW - 8 * YEAR;
  add(store, 1, STATES.delivered, old);
  add(store, 2, STATES.delivered, old);
  assert.equal(store.peekIndex(), 2);
  assert.equal(store.deleteFinishedBefore(NOW - 7 * YEAR), 2);
  assert.equal(store.all().length, 0);
  assert.equal(store.peekIndex(), 2);
});

test("the sale deletes old records in its round, at most once a day", async () => {
  const store = new SaleStore();
  const clock = { t: NOW };
  const logs = [];
  const sale = new AuSale({
    store, btc: mockChain(), xpub: testVpub(), options: { btcNetwork: "test" },
    now: () => clock.t, log: (m) => logs.push(m)
  });
  add(store, 1, STATES.delivered, NOW - 8 * YEAR);
  assert.equal(sale.deleteOldRecords(), 1);
  assert.ok(logs.some((m) => m.includes("older than 7 years")));
  // Another old one, but the day is not over: it waits for the next check.
  add(store, 2, STATES.expired, NOW - 8 * YEAR);
  clock.t = NOW + 3600;
  assert.equal(sale.deleteOldRecords(), 0);
  clock.t = NOW + 86400;
  await sale.tick();
  assert.equal(store.all().length, 0);
});

test("a recent sale is never deleted by the round", async () => {
  const store = new SaleStore();
  const sale = new AuSale({ store, btc: mockChain(), xpub: testVpub(), options: { btcNetwork: "test" }, now: () => NOW });
  add(store, 1, STATES.delivered, NOW - 1 * YEAR);
  await sale.tick();
  assert.equal(store.all().length, 1);
});
