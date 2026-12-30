// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
import { KdfClient } from "../src/kdf-client.js";
import { createTools, ToolError } from "../src/tools.js";
import { buildMcpServer } from "../src/server.js";
import { fixedPrices, noPrices, webPrices } from "../src/prices.js";
import { startMockKdf } from "./fixtures/kdf-mock.js";

let kdfMock;
const PRICES = "BTC=100000,ETH=3000,USDC=1";
const tools = (over = {}) => createTools({ kdf: new KdfClient({ url: kdfMock.url, userpass: kdfMock.userpass }), prices: fixedPrices(PRICES), maxTradeUsd: 2000, pollMs: 1, ...over });

before(async () => { kdfMock = await startMockKdf({ bids: [99000, 99500], asks: [101000] }); });
after(() => kdfMock.close());

test("the engine client refuses non-local hosts and needs a password", () => {
  assert.throws(() => new KdfClient({ url: "http://10.0.0.5:7783", userpass: "x" }), /this machine/);
  assert.throws(() => new KdfClient({ url: "http://example.com:7783", userpass: "x" }), /this machine/);
  assert.throws(() => new KdfClient({ url: "http://127.0.0.1:7783" }), /password/);
});

test("a wrong password is reported without echoing it", async () => {
  const t = createTools({ kdf: new KdfClient({ url: kdfMock.url, userpass: "wrong-secret" }), prices: noPrices() });
  const s = await t.getStatus();
  assert.equal(s.engine.reachable, false);
  assert.ok(!JSON.stringify(s).includes("wrong-secret"));
});

test("status says trading is off and shows the owner's limit", async () => {
  const s = await tools().getStatus();
  assert.equal(s.trading_status.trading_enabled, true);
  assert.equal(s.trading_status.code, "trading_enabled");
  assert.equal(s.trading_status.open_trade_enabled, false);
  assert.equal(s.engine.reachable, true);
  assert.equal(s.per_trade_limit_usd, 2000);
  assert.equal(s.taker_fee_bps, 10);
});

test("balances: a single-address coin and HD coins (polled task)", async () => {
  const { balances } = await tools().getBalances();
  assert.deepEqual(balances.map((b) => b.coin), ["BTC-segwit", "ETH", "USDC-ERC20"]);
  assert.equal(balances[0].spendable, "0.05");
  assert.equal(balances[1].spendable, "1.5");
  assert.equal(balances[1].wallet, "hd");
  assert.equal(balances[2].spendable, "250");
});

test("order book: best bid first, best ask first, unsupported pairs refused", async () => {
  const ob = await tools().getOrderbook({ base: "BTC-segwit", rel: "USDC-ERC20" });
  assert.equal(ob.pair, "BTC/USDC");
  assert.equal(ob.bids[0].price, "99500");
  assert.equal(ob.asks[0].price, "101000");
  await assert.rejects(tools().getOrderbook({ base: "BTC-segwit", rel: "ETH" }), (e) => e instanceof ToolError && e.code === "pair_not_supported");
});

test("quote: $995 BTC sale at the best bid, with every fee and the total cost", async () => {
  const q = await tools().getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" });
  assert.equal(q.price.value, "99500");
  assert.equal(q.price.source, "best_bid");
  assert.equal(q.receive_estimate.amount, "995");
  assert.equal(q.trade_usd, 1000);
  assert.equal(q.exchange_fee.amount, 0.00001);
  assert.equal(q.exchange_fee.usd, 1);
  assert.equal(q.exchange_fee.refundable, false);
  assert.equal(q.network_fees.length, 3);
  assert.equal(q.network_fees_usd, 4.9);
  assert.equal(q.network_fees_up_to_usd, 9.8);
  assert.equal(q.total_cost_up_to_usd, 10.8);
  assert.equal(q.dynamic_minimum.status, "ok");
  assert.equal(q.dynamic_minimum.minimum_usd, 490);
  assert.equal(q.within_limit, true);
  assert.deepEqual(q.blocked_by, ["trading_off_by_owner"]);
  assert.equal(q.can_open_now, false);
});

test("quote: the dynamic minimum blocks small trades and fee spikes", async () => {
  assert.ok((await tools().getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.001" })).blocked_by.includes("fee_too_high"));
  kdfMock.state.spike = 10;
  try {
    const q = await tools().getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" });
    assert.equal(q.dynamic_minimum.status, "fee_too_high");
    assert.equal(q.dynamic_minimum.minimum_usd, 4900);
  } finally {
    kdfMock.state.spike = 1;
  }
});

test("quote: no USD price means the trade is blocked", async () => {
  const q = await tools({ prices: noPrices() }).getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01", price: "100000" });
  assert.equal(q.dynamic_minimum.status, "price_unavailable");
  assert.equal(q.within_limit, null);
  assert.ok(q.blocked_by.includes("price_unavailable"));
});

test("quote: engine errors and bad input come back as clear codes", async () => {
  await assert.rejects(tools().getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.00005", price: "100000" }), (e) => e.code === "engine_refused_quote" && e.extra.engine_error_type === "VolumeTooLow");
  for (const volume of ["-1", "0", "1e3", "abc", "0.1.2", 5]) {
    await assert.rejects(tools().getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume }), (e) => e.code === "bad_volume", String(volume));
  }
  const empty = await startMockKdf({});
  try {
    const t = createTools({ kdf: new KdfClient({ url: empty.url, userpass: empty.userpass }), prices: fixedPrices(PRICES), maxTradeUsd: 100 });
    await assert.rejects(t.getQuote({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" }), (e) => e.code === "no_counter_offer");
  } finally {
    await empty.close();
  }
});

test("open_trade: the owner's per-trade limit blocks a larger trade, and nothing reaches the engine", async () => {
  const before = kdfMock.state.calls.length;
  const t = tools({ maxTradeUsd: 500 });
  const r = await t.openTrade({ base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01", price: "100000" });
  assert.equal(r.opened, false);
  assert.ok(r.blocked_by.includes("over_trade_limit"));
  assert.match(r.message, /above the owner's per-trade limit of \$500/);
  const calls = kdfMock.state.calls.slice(before);
  assert.ok(!calls.some((m) => ["sell", "buy", "setprice", "start_swap"].includes(m)), calls.join(","));
});

test("open_trade: with no limit set, nothing can be opened", async () => {
  const r = await tools({ maxTradeUsd: null }).openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "1", price: "3000" });
  assert.ok(r.blocked_by.includes("no_limit_set"));
  assert.equal(r.opened, false);
});

test("open_trade: within limit and above the minimum, with trading off by the owner, it reports trading_off_by_owner and never sells", async () => {
  const before = kdfMock.state.calls.length;
  const r = await tools().openTrade({ base: "ETH", rel: "USDC-ERC20", volume: "0.1", price: "3000" });
  assert.deepEqual(r.blocked_by, ["trading_off_by_owner"]);
  assert.equal(r.opened, false);
  assert.ok(!kdfMock.state.calls.slice(before).includes("sell"));
});

test("web prices: Binance first, CoinGecko fills gaps, and the cache holds", async () => {
  let calls = [];
  const fetchImpl = async (url) => {
    calls.push(url);
    if (url.includes("binance")) return { ok: true, json: async () => [{ symbol: "BTCUSDT", price: "100000.5" }, { symbol: "ETHUSDT", price: "3000" }] };
    return { ok: true, json: async () => ({ "usd-coin": { usd: 0.9999 }, bitcoin: { usd: 1 } }) };
  };
  const p = webPrices({ fetchImpl });
  const usd = await p.load(1000);
  assert.equal(usd("BTC-segwit"), 100000.5);
  assert.equal(usd("USDC-ERC20"), 0.9999);
  assert.equal(usd("XYZ"), null);
  await p.load(2000);
  assert.equal(calls.length, 2);
  const down = webPrices({ fetchImpl: async () => { throw new Error("offline"); } });
  assert.equal((await down.load())("BTC"), null);
});

test("over MCP: tools are listed and get_quote / open_trade answer", async () => {
  const server = buildMcpServer(tools({ maxTradeUsd: 500 }));
  const [a, b] = InMemoryTransport.createLinkedPair();
  const client = new Client({ name: "test-agent", version: "1.0.0" });
  await Promise.all([server.connect(a), client.connect(b)]);
  const names = (await client.listTools()).tools.map((t) => t.name).sort();
  assert.deepEqual(names, ["get_balances", "get_orderbook", "get_quote", "get_status", "get_trade_status", "open_trade"]);
  const q = await client.callTool({ name: "get_quote", arguments: { base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" } });
  assert.equal(q.structuredContent.total_cost_up_to_usd, 10.8);
  const o = await client.callTool({ name: "open_trade", arguments: { base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" } });
  assert.equal(o.structuredContent.opened, false);
  assert.ok(o.structuredContent.blocked_by.includes("over_trade_limit"));
  const bad = await client.callTool({ name: "get_orderbook", arguments: { base: "AU", rel: "USDC-ERC20" } });
  assert.equal(bad.isError, true);
  assert.match(bad.content[0].text, /pair_not_supported/);
  await client.close();
});

test("the quote shows the fee rate the engine actually charged", async () => {
  const q = await tools().getQuote({ base: "ETH", rel: "USDC-ERC20", volume: "1", price: "3000" });
  assert.equal(q.exchange_fee.rate_bps, 10);
  assert.equal(q.exchange_fee.effective_rate_bps, 10);
});
