// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { base58check } from "../src/btc-watch.js";
import { AuSale, isAuP2pkh } from "../src/sale.js";
import { SaleStore, STATES } from "../src/store.js";
import { ElectrumClient } from "../src/electrum.js";
import { mockAuWallet, mockChain, startMockElectrum, testVpub } from "./fixtures/mocks.js";

const VPUB = testVpub();
const auAddr = () => base58check(Uint8Array.from([0, ...randomBytes(20)]));

function setup(options = {}, { wallet = mockAuWallet(), store = new SaleStore(), clock = { t: 1_800_000_000 } } = {}) {
  const chain = mockChain();
  chain.addrOfScriptHash = (sh) => store.all().find((o) => o.scriptHash === sh)?.btcAddress;
  const logs = [];
  const sale = new AuSale({
    store, btc: chain, auWallet: wallet, xpub: VPUB,
    options: { saleOpen: true, sendMode: "live", btcNetwork: "test", ...options },
    now: () => clock.t, log: (m) => logs.push(m)
  });
  sale.btcTip = 0; // as if a round had read the BTC height (the mock chain starts below every payment)
  return { sale, chain, wallet, store, clock, logs };
}

test("closed by default: no orders until the sale is turned on", () => {
  const store = new SaleStore();
  const sale = new AuSale({ store, btc: mockChain(), xpub: VPUB, options: { btcNetwork: "test" } });
  assert.throws(() => sale.createOrder({ auAddress: auAddr() }), { code: "SALE_NOT_OPEN" });
  assert.equal(sale.status().open, false);
  assert.equal(sale.opt.sendMode, "off");
});

test("a test network never takes a mainnet zpub, and mainnet never takes a vpub", () => {
  const zpub = "zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs";
  assert.throws(() => new AuSale({ store: new SaleStore(), btc: mockChain(), xpub: zpub, options: { btcNetwork: "test" } }));
  assert.throws(() => new AuSale({ store: new SaleStore(), btc: mockChain(), xpub: VPUB, options: { btcNetwork: "main" } }));
});

test("orders: AU P2PKH only, a fresh BTC address each, the same order again for the same AU address", () => {
  const { sale } = setup();
  assert.throws(() => sale.createOrder({ auAddress: "hello" }), { code: "BAD_AU_ADDRESS" });
  assert.throws(() => sale.createOrder({ auAddress: base58check(Uint8Array.from([5, ...randomBytes(20)])) }), { code: "BAD_AU_ADDRESS" });
  assert.equal(isAuP2pkh("1BoatSLRHtKNngkdXEeobR76b53LETtpyT"), true);
  const a = auAddr();
  const o1 = sale.createOrder({ auAddress: a });
  const o2 = sale.createOrder({ auAddress: a });
  const o3 = sale.createOrder({ auAddress: auAddr() });
  assert.equal(o1.orderId, o2.orderId);
  assert.notEqual(o1.pay.btc_address, o3.pay.btc_address);
  assert.match(o1.pay.btc_address, /^tb1q/);
  assert.equal(o1.pay.btc_amount, "0.00100000");
  assert.equal(o1.get.au_amount, "0.001");
  assert.equal(o1.pay.uri, `bitcoin:${o1.pay.btc_address}?amount=0.00100000`);
});

test("happy path: AU goes out only after 2 BTC confirmations, once", async () => {
  const { sale, chain, wallet } = setup();
  const a = auAddr();
  const o = sale.createOrder({ auAddress: a });
  chain.pay(o.pay.btc_address, "0.001");
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.seen);
  chain.mine(1);
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.seen, "1 confirmation is not enough");
  assert.equal(wallet.sends.length, 0);
  chain.mine(1);
  await sale.tick();
  const done = sale.getOrder(o.orderId);
  assert.equal(done.state, STATES.delivered);
  assert.match(done.auTxid, /^[0-9a-f]{64}$/);
  assert.deepEqual(wallet.sends, [{ address: a, amount: "0.001", comment: `autrade-sale ${o.orderId}` }]);
  await sale.tick();
  await sale.tick();
  assert.equal(wallet.sends.length, 1, "never sent twice");
  assert.throws(() => sale.createOrder({ auAddress: a }), { code: "ALREADY_USED" });
});

test("two buyers paying from the same address (one exchange): both get their AU", async () => {
  const { sale, chain, wallet } = setup();
  const o1 = sale.createOrder({ auAddress: auAddr() });
  const o2 = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o1.pay.btc_address, "0.001", { from: "tb1qsamepayer", confirmations: 3 });
  await sale.tick();
  chain.pay(o2.pay.btc_address, "0.001", { from: "tb1qsamepayer", confirmations: 3 });
  await sale.tick();
  assert.equal(sale.getOrder(o1.orderId).state, STATES.delivered);
  assert.equal(sale.getOrder(o2.orderId).state, STATES.delivered);
  assert.equal(wallet.sends.length, 2);
  assert.equal(sale.status().rules.once_per_paying_btc_address, undefined);
});

test("too little, too late, or nothing: no AU, and the order says why", async () => {
  const { sale, chain, clock, wallet } = setup();
  const under = sale.createOrder({ auAddress: auAddr() });
  const none = sale.createOrder({ auAddress: auAddr() });
  const late = sale.createOrder({ auAddress: auAddr() });
  chain.pay(under.pay.btc_address, "0.0009", { confirmations: 5 });
  await sale.tick();
  assert.equal(sale.getOrder(under.orderId).state, STATES.seen);
  clock.t += 3600 + 1800 + 1;
  chain.pay(late.pay.btc_address, "0.001", { confirmations: 5 });
  await sale.tick();
  assert.equal(sale.getOrder(under.orderId).reason, "UNDERPAID");
  assert.equal(sale.getOrder(none.orderId).state, STATES.expired);
  assert.equal(sale.getOrder(late.orderId).reason, "LATE_PAYMENT");
  assert.equal(wallet.sends.length, 0);
});

test("paid more: AU still goes out, with a note for the books", async () => {
  const { sale, chain, store } = setup();
  const o = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o.pay.btc_address, "0.002", { confirmations: 2 });
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.delivered);
  assert.equal(store.get(o.orderId).reviewReason, "OVERPAID_NOTE");
  assert.equal(store.get(o.orderId).paidSats, 200000);
});

test("a send that times out is never retried and waits for a person; restart turns 'sending' into review", async () => {
  const wallet = mockAuWallet();
  const store = new SaleStore();
  const { sale, chain } = setup({}, { wallet, store });
  const o = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 2 });
  wallet.failNext = "timeout";
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).reason, "SEND_UNCERTAIN");
  await sale.tick();
  assert.equal(wallet.sends.length, 0);

  // Simulate a crash in the middle of a send.
  const o2 = sale.createOrder({ auAddress: auAddr() });
  store.update(o2.orderId, { state: STATES.sending }, 1);
  const again = new AuSale({ store, btc: chain, auWallet: wallet, xpub: VPUB, options: { saleOpen: true, sendMode: "live", btcNetwork: "test" } });
  again.btcTip = 0;
  assert.equal(again.getOrder(o2.orderId).reason, "SEND_UNCERTAIN");
});

test("low stock, wrong chain or a closed send switch: nothing is sent, the order stays paid", async () => {
  const wallet = mockAuWallet({ balance: 0.0012 });
  const { sale, chain } = setup({}, { wallet });
  const o = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 2 });
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.paid);
  assert.equal(sale.status().stock, "low");
  wallet.balance = 1;
  wallet.chainName = "test";
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.paid);
  wallet.chainName = "main";
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.delivered);

  const off = setup({ sendMode: "off" });
  const p = off.sale.createOrder({ auAddress: auAddr() });
  off.chain.pay(p.pay.btc_address, "0.001", { confirmations: 2 });
  await off.sale.tick();
  assert.equal(off.sale.getOrder(p.orderId).state, STATES.paid);
  assert.equal(off.wallet.sends.length, 0);
});

test("daily limit and open-order limit", async () => {
  const { sale, chain, wallet } = setup({ maxDeliveriesPerDay: 2, maxOpenOrders: 5 });
  const orders = [1, 2, 3].map(() => sale.createOrder({ auAddress: auAddr() }));
  orders.forEach((o, i) => chain.pay(o.pay.btc_address, "0.001", { from: `tb1qp${i}`, confirmations: 2 }));
  await sale.tick();
  assert.equal(wallet.sends.length, 2);
  assert.equal(sale.getOrder(orders[2].orderId).state, STATES.paid);
  sale.createOrder({ auAddress: auAddr() });
  sale.createOrder({ auAddress: auAddr() });
  sale.createOrder({ auAddress: auAddr() });
  sale.createOrder({ auAddress: auAddr() });
  sale.createOrder({ auAddress: auAddr() });
  assert.throws(() => sale.createOrder({ auAddress: auAddr() }), { code: "BUSY" });
});

test("BTC backend down: nothing changes, it tries again next round", async () => {
  const { sale, chain } = setup();
  const o = sale.createOrder({ auAddress: auAddr() });
  chain.pay(o.pay.btc_address, "0.001", { confirmations: 2 });
  chain.state.fail = true;
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.awaiting);
  chain.state.fail = false;
  await sale.tick();
  assert.equal(sale.getOrder(o.orderId).state, STATES.delivered);
});

test("the Electrum client reads payments and payer addresses over TCP", async () => {
  const store = new SaleStore();
  const chain = mockChain();
  chain.addrOfScriptHash = (sh) => store.all().find((o) => o.scriptHash === sh)?.btcAddress;
  const srv = await startMockElectrum(chain);
  const client = new ElectrumClient({ host: "127.0.0.1", port: srv.port, useTls: false });
  const wallet = mockAuWallet();
  const sale = new AuSale({ store, btc: client, auWallet: wallet, xpub: VPUB, options: { saleOpen: true, sendMode: "live", btcNetwork: "test" } });
  sale.btcTip = 0;
  try {
    const o = sale.createOrder({ auAddress: auAddr() });
    chain.pay(o.pay.btc_address, "0.001", { from: "tb1qviaelectrum", confirmations: 2 });
    await sale.tick();
    const done = store.get(o.orderId);
    assert.equal(done.state, STATES.delivered);
    assert.deepEqual(done.payerAddresses, ["tb1qviaelectrum"]);
  } finally {
    client.close();
    await srv.close();
  }
});
