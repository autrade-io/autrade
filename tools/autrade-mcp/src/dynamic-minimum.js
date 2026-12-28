// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// JavaScript copy of lib/model/autrade/dynamic_minimum.dart, so the MCP
// server blocks the same trades the web app blocks. Keep the numbers in sync
// with that file, web/fees/fees.json and web/llms.txt.

export const STATUS = Object.freeze({
  ok: "ok",
  feeTooHigh: "fee_too_high",
  belowDynamicMinimum: "below_dynamic_minimum",
  priceUnavailable: "price_unavailable"
});

export const STANDARD_CONFIG = Object.freeze({
  bufferMultiplier: 2.0,
  maxNetworkFeeShare: 0.02,
  floorUsdByPair: { "BTC/USDC": 50, "ETH/USDC": 10 },
  defaultFloorUsd: 50,
  engineMinVolumeByTicker: { BTC: 0.0000546, ETH: 0.000000000000000001, USDC: 0.000001 }
});

/**
 * `BTC-segwit` -> `BTC`, `USDC-ERC20` -> `USDC`.
 * @param {string} abbr Coin abbreviation.
 * @returns {string} Upper-case base ticker.
 */
export const baseTicker = (abbr) => String(abbr).split("-")[0].toUpperCase();

/**
 * Pair name with USDC as the quote coin, as in fees.json.
 * @param {string} a One coin.
 * @param {string} b The other coin.
 * @returns {string} Such as "BTC/USDC"; without USDC the tickers are sorted.
 */
export function pairKey(a, b) {
  const x = baseTicker(a);
  const y = baseTicker(b);
  if (x === "USDC") return `${y}/USDC`;
  if (y === "USDC") return `${x}/USDC`;
  return [x, y].sort().join("/");
}

/**
 * The fixed USD floor for a pair ($50 BTC/USDC, $10 ETH/USDC, else the default).
 * @param {string} sell Coin sold.
 * @param {string} buy Coin bought.
 * @param {object} [config] Minimum settings (default STANDARD_CONFIG).
 * @returns {number} Floor in USD.
 */
export function floorUsdFor(sell, buy, config = STANDARD_CONFIG) {
  return config.floorUsdByPair[pairKey(sell, buy)] ?? config.defaultFloorUsd;
}

/**
 * networkFees: every network fee in the quote ({coin, amount}): sending the
 * coin, receiving the other coin, and the transaction that pays the exchange fee.
 * usdPrice(coin) returns a number or null.
 * Minimum = max(engine minimum, pair floor, network fees x buffer / max share).
 * @param {object} q sellCoin, buyCoin, sellAmount, networkFees, usdPrice,
 *   exchangeFee ({coin, amount} or null) and config.
 * @returns {object} status (ok, fee_too_high, below_dynamic_minimum or
 *   price_unavailable), the USD figures used, and allowsTrade. Without a
 *   price for the sold coin or any fee coin, the trade is not allowed.
 * Never throws for missing prices.
 */
export function evaluateDynamicMinimum({ sellCoin, buyCoin, sellAmount, networkFees, usdPrice, exchangeFee = null, config = STANDARD_CONFIG }) {
  const floorUsd = floorUsdFor(sellCoin, buyCoin, config);
  const sellPrice = usdPrice(sellCoin);

  let feesUsd = 0;
  for (const fee of networkFees) {
    if (!(fee.amount > 0)) continue;
    const p = usdPrice(fee.coin);
    if (p == null) { feesUsd = null; break; }
    feesUsd += fee.amount * p;
  }

  let exchangeFeeUsd = null;
  if (exchangeFee) {
    const p = usdPrice(exchangeFee.coin);
    exchangeFeeUsd = p == null ? null : exchangeFee.amount * p;
  }

  if (sellPrice == null || !(sellPrice > 0) || feesUsd == null) {
    return {
      status: STATUS.priceUnavailable, tradeUsd: null, minimumUsd: null, networkFeesUsd: feesUsd,
      networkFeesUpToUsd: null, exchangeFeeUsd, totalCostUpToUsd: null, floorUsd, engineMinUsd: null, minByFeeUsd: null,
      allowsTrade: false
    };
  }

  const tradeUsd = sellAmount * sellPrice;
  const engineMinUsd = (config.engineMinVolumeByTicker[baseTicker(sellCoin)] ?? 0) * sellPrice;
  const feesUpToUsd = feesUsd * config.bufferMultiplier;
  const minByFeeUsd = feesUpToUsd / config.maxNetworkFeeShare;
  const minimumUsd = Math.max(engineMinUsd, floorUsd, minByFeeUsd);

  let status;
  if (tradeUsd >= minimumUsd) status = STATUS.ok;
  else if (tradeUsd < minByFeeUsd) status = STATUS.feeTooHigh;
  else status = STATUS.belowDynamicMinimum;

  return {
    status, tradeUsd, minimumUsd, networkFeesUsd: feesUsd, networkFeesUpToUsd: feesUpToUsd, exchangeFeeUsd,
    totalCostUpToUsd: feesUpToUsd + (exchangeFeeUsd ?? 0), floorUsd, engineMinUsd, minByFeeUsd,
    allowsTrade: status === STATUS.ok
  };
}
