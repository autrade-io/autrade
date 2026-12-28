// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// USD prices for the dynamic minimum and the per-trade limit.
// Same sources as the web app: Binance, with CoinGecko as the backup.
// No Komodo or Gleec price hosts.
import { baseTicker } from "./dynamic-minimum.js";

const BINANCE = { BTC: "BTCUSDT", ETH: "ETHUSDT", USDC: "USDCUSDT" };
const COINGECKO = { BTC: "bitcoin", ETH: "ethereum", USDC: "usd-coin" };

/**
 * "BTC=100000,ETH=3000,USDC=1" -> provider that never calls out.
 * @param {string} spec Comma-separated TICKER=price pairs; bad parts are skipped.
 * @returns {{source: string, load: function(): Promise<function(string): (number|null)>}}
 */
export function fixedPrices(spec) {
  const map = {};
  for (const part of String(spec || "").split(",")) {
    const [k, v] = part.split("=").map((s) => s && s.trim());
    const n = Number(v);
    if (k && Number.isFinite(n) && n > 0) map[k.toUpperCase()] = n;
  }
  return { source: "fixed", async load() { return (coin) => map[baseTicker(coin)] ?? null; } };
}

/**
 * Provider with no prices; every trade then needs a price and is refused.
 * @returns {{source: string, load: function(): Promise<function(): null>}}
 */
export function noPrices() {
  return { source: "none", async load() { return () => null; } };
}

/**
 * Provider that reads BTC, ETH and USDC prices from Binance and fills any
 * missing ones from CoinGecko. Results are cached for cacheMs.
 * @param {object} [opts] fetchImpl, cacheMs (default 60000) and timeoutMs
 *   (default 8000 per request).
 * @returns {{source: string, load: function(number=): Promise<function(string): (number|null)>}}
 *   load never throws; a price that could not be read is null.
 */
export function webPrices({ fetchImpl = globalThis.fetch, cacheMs = 60000, timeoutMs = 8000 } = {}) {
  let cache = null;
  // Fetches JSON with a timeout; throws on a non-2xx status.
  const get = async (url) => {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), timeoutMs);
    try {
      const r = await fetchImpl(url, { signal: ctrl.signal, headers: { Accept: "application/json" } });
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      return await r.json();
    } finally {
      clearTimeout(t);
    }
  };
  /** @returns {Promise<Object<string, number>>} Prices from Binance by ticker. */
  async function fromBinance() {
    const symbols = encodeURIComponent(JSON.stringify(Object.values(BINANCE)));
    const list = await get(`https://api.binance.com/api/v3/ticker/price?symbols=${symbols}`);
    const map = {};
    for (const [t, sym] of Object.entries(BINANCE)) {
      const row = Array.isArray(list) ? list.find((x) => x.symbol === sym) : null;
      const n = row ? Number(row.price) : NaN;
      if (Number.isFinite(n) && n > 0) map[t] = n;
    }
    return map;
  }
  /** @returns {Promise<Object<string, number>>} Prices from CoinGecko by ticker. */
  async function fromCoinGecko() {
    const ids = Object.values(COINGECKO).join(",");
    const j = await get(`https://api.coingecko.com/api/v3/simple/price?ids=${ids}&vs_currencies=usd`);
    const map = {};
    for (const [t, id] of Object.entries(COINGECKO)) {
      const n = Number(j?.[id]?.usd);
      if (Number.isFinite(n) && n > 0) map[t] = n;
    }
    return map;
  }
  return {
    source: "binance, coingecko backup",
    async load(now = Date.now()) {
      if (!cache || now - cache.at > cacheMs) {
        let map = {};
        try { map = await fromBinance(); } catch { map = {}; }
        if (Object.keys(map).length < Object.keys(BINANCE).length) {
          try { map = { ...(await fromCoinGecko()), ...map }; } catch { /* keep what we have */ }
        }
        cache = { at: now, map };
      }
      const map = cache.map;
      return (coin) => map[baseTicker(coin)] ?? null;
    }
  };
}
