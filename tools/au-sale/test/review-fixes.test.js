// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Scenarios from the Dec 24 logic review: restore from an older backup,
// payments older than the order, payments stuck unconfirmed, open-order slots.
import test from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { AuSale } from "../src/sale.js";
import { SaleStore, STATES } from "../src/store.js";
import { electrumScriptHash, parseExtendedPublicKey, receiveAddress, base58check } from "../src/btc-watch.js";
import { mockAuWallet, mockChain, testVpub } from "./fixtures/mocks.js";

const VPUB = testVpub();
const auAddr = () => base58check(Uint8Array.from([0, ...randomBytes(20)]));

/** Chain whose history lookup knows the sale's first 20 deposit addresses. */
function chainForVpub() {
  const chain = mockChain();
  const acc = parseExtendedPublicKey(VPUB);
  const map = new Map();
  for (let i = 0; i < 20; i++) {
    const { address, scriptPubKeyHex } = receiveAddress(acc, i, "test");
    map.set(electrumScriptHash(scriptPubKeyHex), address);
  }
  chain.addrOfScriptHash = (sh) => map.get(sh);
  return chain;
}
function newSale(store, chain, wallet, clock = { t: 1_800_000_000 }) {
  return new AuSale({ store, btc: chain, auWallet: wallet, xpub: VPUB, now: () => clock.t,
    options: { saleOpen: true, sendMode: "live", btcNetwork: "test" } });
}

test("orders wait until the BTC height is known", async () => {
  const chain = chainForVpub();
  const sale = newSale(new SaleStore(), chain, mockAuWallet());
  assert.throws(() => sale.createOrder({ auAddress: auAddr() }), { code: "BTC_BACKEND_NOT_READY" });
  await sale.syncBtc();
  assert.doesNotThrow(() => sale.createOrder({ auAddress: auAddr() }));
});

test("restore from an older backup: a used deposit address is skipped, and an old payment never pays a new order", async () => {
  const chain = chainForVpub();
  const wallet = mockAuWallet();
  const first = newSale(new SaleStore(), chain, wallet);
  await first.syncBtc();
  const o1 = first.createOrder({ auAddress: auAddr() });
  chain.pay(o1.pay.btc_address, "0.001");
  chain.mine(2);
  await first.tick();
  assert.equal(first.getOrder(o1.orderId).state, STATES.delivered);

  // The database comes back from a backup made before order 1.
  const second = newSale(new SaleStore(), chain, wallet);
  await second.syncBtc();
  const o2 = second.createOrder({ auAddress: auAddr() });
  assert.notEqual(o2.pay.btc_address, o1.pay.btc_address, "the used address is skipped");
  await second.tick();
  assert.equal(second.getOrder(o2.orderId).state, STATES.awaiting);
  assert.equal(wallet.sends.length, 1, "no AU without a new payment");
});

test("a payment confirmed before the order was made is ignored", async () => {
  const chain = chainForVpub();
  const wallet = mockAuWallet();
  const store = new SaleStore();
  const sale = newSale(store, chain, wallet);
  await sale.syncBtc();
  const o = sale.createOrder({ auAddress: auAddr() });
  // Pretend the address was already paid in an earlier block (the skip found nothing then).
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 3 });
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.awaiting);
  assert.equal(wallet.sends.length, 0);
  chain.pay(o.pay.btc_address, "0.001");
  chain.mine(2);
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.delivered);
  assert.equal(wallet.sends.length, 1);
});

test("a payment still unconfirmed after a day goes to review and frees its slot", async () => {
  const chain = chainForVpub();
  const clock = { t: 1_800_000_000 };
  const store = new SaleStore();
  const sale = newSale(store, chain, mockAuWallet(), clock);
  await sale.syncBtc();
  const o = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o.pay.btc_address, "0.001");
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.seen);
  clock.t += 86400 + 1;
  await sale.tick();
  const v = sale.getOrder(o.orderId);
  assert.equal(v.state, STATES.review);
  assert.equal(v.reason, "UNCONFIRMED_TOO_LONG");
  assert.equal(store.countOpen(clock.t), 0);
});

test("unpaid orders stop holding a slot when their hour is over", async () => {
  const chain = chainForVpub();
  const clock = { t: 1_800_000_000 };
  const store = new SaleStore();
  const sale = new AuSale({ store, btc: chain, auWallet: mockAuWallet(), xpub: VPUB, now: () => clock.t,
    options: { saleOpen: true, sendMode: "live", btcNetwork: "test", maxOpenOrders: 3 } });
  await sale.syncBtc();
  for (let i = 0; i < 3; i++) sale.createOrder({ auAddress: auAddr() });
  assert.throws(() => sale.createOrder({ auAddress: auAddr() }), { code: "BUSY" });
  clock.t += 3600 + 1;
  assert.doesNotThrow(() => sale.createOrder({ auAddress: auAddr() }));
});
