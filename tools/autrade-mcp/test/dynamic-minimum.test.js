// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Same cases as test_units/tests/autrade/dynamic_minimum_test.dart, so the
// MCP server and the web app agree.
import { test } from "node:test";
import assert from "node:assert/strict";
import { evaluateDynamicMinimum, baseTicker, pairKey, floorUsdFor } from "../src/dynamic-minimum.js";

const prices = { "BTC-segwit": 100000, ETH: 3000, "USDC-ERC20": 1 };
const price = (c) => prices[c] ?? null;
const close = (a, b, eps = 1e-6) => assert.ok(Math.abs(a - b) < eps, `${a} != ${b}`);
const btcFees = (s) => [{ coin: "BTC-segwit", amount: 0.00002 * s }, { coin: "ETH", amount: 0.0003 * s }, { coin: "BTC-segwit", amount: 0.00002 * s }];
const btc = (v, s = 1) => evaluateDynamicMinimum({ sellCoin: "BTC-segwit", buyCoin: "USDC-ERC20", sellAmount: v, networkFees: btcFees(s), usdPrice: price, exchangeFee: { coin: "BTC-segwit", amount: 0.00001 } });

test("pair names and tickers", () => {
  assert.equal(baseTicker("BTC-segwit"), "BTC");
  assert.equal(pairKey("USDC-ERC20", "BTC-segwit"), "BTC/USDC");
  assert.equal(pairKey("ETH", "USDC-ERC20"), "ETH/USDC");
  assert.equal(floorUsdFor("ETH", "USDC-ERC20"), 10);
  assert.equal(floorUsdFor("USDC-ERC20", "BTC-segwit"), 50);
});

test("normal fees: minimum follows the fee rule and a $1000 trade passes", () => {
  const r = btc(0.01);
  assert.equal(r.status, "ok");
  close(r.networkFeesUsd, 4.9);
  close(r.networkFeesUpToUsd, 9.8);
  close(r.minimumUsd, 490);
  close(r.totalCostUpToUsd, 10.8);
});

test("2x spike still passes, 10x spike is fee_too_high, small trade is fee_too_high", () => {
  close(btc(0.01, 2).minimumUsd, 980);
  assert.equal(btc(0.01, 2).status, "ok");
  close(btc(0.01, 10).minimumUsd, 4900);
  assert.equal(btc(0.01, 10).status, "fee_too_high");
  assert.equal(btc(0.001).status, "fee_too_high");
});

test("ETH/USDC: the $10 floor applies when fees are low", () => {
  const eth = (a) => evaluateDynamicMinimum({ sellCoin: "ETH", buyCoin: "USDC-ERC20", sellAmount: a, networkFees: [{ coin: "ETH", amount: 0.00001 }], usdPrice: price });
  assert.equal(eth(0.002).minimumUsd, 10);
  assert.equal(eth(0.002).status, "below_dynamic_minimum");
  assert.equal(eth(0.004).status, "ok");
});

test("the engine minimum wins when it is the largest", () => {
  const r = evaluateDynamicMinimum({ sellCoin: "BTC-segwit", buyCoin: "USDC-ERC20", sellAmount: 0.00005, networkFees: [], usdPrice: () => 1000000 });
  close(r.engineMinUsd, 54.6);
  assert.equal(r.status, "below_dynamic_minimum");
});

test("a missing price blocks the trade with price_unavailable", () => {
  assert.equal(evaluateDynamicMinimum({ sellCoin: "BTC-segwit", buyCoin: "USDC-ERC20", sellAmount: 1, networkFees: [], usdPrice: () => null }).status, "price_unavailable");
  const r = evaluateDynamicMinimum({ sellCoin: "BTC-segwit", buyCoin: "USDC-ERC20", sellAmount: 1, networkFees: [{ coin: "XYZ", amount: 1 }], usdPrice: (c) => (c === "XYZ" ? null : 100000) });
  assert.equal(r.status, "price_unavailable");
  assert.equal(r.allowsTrade, false);
});
