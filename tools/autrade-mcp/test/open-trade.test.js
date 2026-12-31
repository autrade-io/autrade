// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// open_trade with the owner's trading switch on: what reaches the engine's
// sell, and what never does. Mock engine only; no network, no money.
import { test, before, after, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { KdfClient } from "../src/kdf-client.js";
import { createTools } from "../src/tools.js";
import { fixedPrices, noPrices } from "../src/prices.js";
import { startMockKdf } from "./fixtures/kdf-mock.js";

let kdf;
const PRICES = "BTC=100000,ETH=3000,USDC=1";
const tools = (over = {}) => createTools({ kdf: new KdfClient({ url: kdf.url, userpass: kdf.userpass }), prices: fixedPrices(PRICES), maxTradeUsd: 2000, tradingOn: true, pollMs: 1, ...over });
const UUID = "5b1f2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d";

before(async () => { kdf = await startMockKdf({ bids: [2990, 2995], asks: [3010] }); });
after(() => kdf.close());
beforeEach(() => { kdf.state.sells = []; kdf.state.sellError = null; kdf.state.swapEvents = null; });

test("trading on: a trade within every check is sent once as a FillOrKill sell at the quoted price", async () => {
  const r = await tools().openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000" });
  assert.equal(r.opened, true);
  assert.equal(r.uuid, UUID);
  assert.deepEqual(kdf.state.sells, [{ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000", order_type: { type: "FillOrKill" } }]);
  assert.deepEqual(r.quote.blocked_by, []);
  assert.equal(r.quote.can_open_now, true);
  assert.equal(r.quote.trading_status.open_trade_enabled, true);
});

test("trading on: without a price it sells at the best bid", async () => {
  const r = await tools().openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1" });
  assert.equal(r.opened, true);
  assert.equal(kdf.state.sells[0].price, "2995");
});

test("trading on: the per-trade limit, a missing limit, a missing price and the minimum each stop the sell", async () => {
  const cases = [
    [{ maxTradeUsd: 100 }, { volume: "0.1", price: "3000" }, "over_trade_limit", /per-trade limit of \$100/],
    [{ maxTradeUsd: null }, { volume: "0.1", price: "3000" }, "no_limit_set", /has not set a per-trade limit/],
    [{ prices: noPrices() }, { volume: "0.1", price: "3000" }, "price_unavailable", /No USD price/],
    [{}, { volume: "0.001", price: "3000" }, "below_dynamic_minimum", /below the minimum/]
  ];
  for (const [over, args, code, msg] of cases) {
    const r = await tools(over).openTrade({ base: "ETH", rel: "USDC-ERC20", ...args });
    assert.equal(r.opened, false, code);
    assert.ok(r.blocked_by.includes(code), `${code}: ${r.blocked_by}`);
    assert.match(r.message, msg);
  }
  assert.deepEqual(kdf.state.sells, []);
});

test("trading on only when the owner says so: the default is off", async () => {
  const r = await tools({ tradingOn: undefined }).openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000" });
  assert.deepEqual(r.blocked_by, ["trading_off_by_owner"]);
  assert.match(r.message, /AUTRADE_MCP_TRADING/);
  const r2 = await tools({ tradingOn: "true" }).openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000" });
  assert.deepEqual(r2.blocked_by, ["trading_off_by_owner"], "only the boolean true turns trading on");
  assert.deepEqual(kdf.state.sells, []);
});

test("trading on: bad input never reaches the sell", async () => {
  for (const args of [{ volume: "-1" }, { volume: "1e3" }, { volume: "0.1", price: "abc" }, { base: "ETH", rel: "ETH", volume: "0.1" }, { base: "AU", rel: "USDC-ERC20", volume: "1" }]) {
    await assert.rejects(tools().openTrade({ base: "ETH", rel: "USDC-ERC20", ...args }));
  }
  assert.deepEqual(kdf.state.sells, []);
});

test("trading on: an engine refusal comes back as engine_refused_trade", async () => {
  kdf.state.sellError = "Not enough balance";
  await assert.rejects(tools().openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000" }), (e) => e.code === "engine_refused_trade" && /Not enough balance/.test(e.message));
});

test("get_trade_status: running, finished and failed swaps", async () => {
  const t = tools();
  let s = await t.getTradeStatus({ uuid: UUID });
  assert.equal(s.state, "running");
  assert.equal(s.last_event, "TakerFeeSent");
  assert.deepEqual(s.sent, { coin: "ETH", amount: "0.1" });
  kdf.state.swapEvents = ["Started", "Negotiated", "TakerFeeSent", "MakerPaymentReceived", "TakerPaymentSent", "MakerPaymentSpent", "Finished"];
  s = await t.getTradeStatus({ uuid: UUID });
  assert.equal(s.state, "finished");
  kdf.state.swapEvents = ["Started", "Negotiated", "TakerFeeSent", "MakerPaymentValidateFailed", "Finished"];
  s = await t.getTradeStatus({ uuid: UUID });
  assert.equal(s.state, "failed");
  assert.equal(s.failed_at, "MakerPaymentValidateFailed");
  assert.match(s.note, /not refunded/);
});

test("get_trade_status: a bad uuid is a clear error", async () => {
  await assert.rejects(tools().getTradeStatus({ uuid: "x; drop" }), (e) => e.code === "bad_uuid");
});

test("get_trade_status: before a swap exists it tells matching from not_matched", async () => {
  const other = "00000000-0000-4000-8000-000000000000";
  kdf.state.orderOpen = true;
  try {
    const m = await tools().getTradeStatus({ uuid: other });
    assert.equal(m.state, "matching");
  } finally {
    kdf.state.orderOpen = false;
  }
  const n = await tools().getTradeStatus({ uuid: other });
  assert.equal(n.state, "not_matched");
  assert.match(n.message, /nothing was paid/);
});

test("Dec 31 live case: a repeating price is sent as the engine's exact fraction, never its rounded decimal", async () => {
  // A maker selling 12 USDC for 0.00736 ETH: 12 / 0.00736 = 75000/46 USDC per ETH,
  // a repeating decimal. The engine's 100-digit decimal ends rounded up.
  const longUp = "1630.434782608695652173913043478260869565217391304347826086956521739130434782608695652173913043478261";
  const saved = kdf.state.bids;
  kdf.state.bids = [{ decimal: longUp, numer: "75000", denom: "46" }];
  try {
    const r = await tools({ maxTradeUsd: 30 }).openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.00736" });
    assert.equal(r.opened, true);
    assert.deepEqual(kdf.state.sells[0].price, { numer: "75000", denom: "46" });
    assert.equal(r.quote.price.value, "1630.4347826");
    assert.deepEqual(r.quote.price.exact, { numer: "75000", denom: "46" });
    const ob = await tools().getOrderbook({ base: "ETH", rel: "USDC-ERC20" });
    assert.equal(ob.bids[0].price, "1630.4347826");
    assert.ok(ob.bids[0].price.length < 20);
  } finally {
    kdf.state.bids = saved;
  }
});

test("a price the agent gives is sent exactly as given", async () => {
  await tools().openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "2999.5" });
  assert.equal(kdf.state.sells[0].price, "2999.5");
});

test("balances: HD coins never go through my_balance, a single-address coin still does", async () => {
  const before = kdf.state.calls.length;
  const b = await tools().getBalances();
  const calls = kdf.state.calls.slice(before);
  assert.equal(calls.filter((m) => m === "my_balance").length, 1, "only BTC-segwit, the single-address coin in the mock");
  assert.equal(b.balances.find((x) => x.coin === "ETH").spendable, "1.5");
  assert.equal(b.balances.find((x) => x.coin === "BTC-segwit").address, "bc1qtestaddress");
});
