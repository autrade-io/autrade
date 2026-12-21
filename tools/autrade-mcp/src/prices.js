// USD prices for the dynamic minimum and the per-trade limit.
// Same sources as the web app: Binance, with CoinGecko as the backup.
// No Komodo or Gleec price hosts.
import { baseTicker } from "./dynamic-minimum.js";

const BINANCE = { BTC: "BTCUSDT", ETH: "ETHUSDT", USDC: "USDCUSDT" };
const COINGECKO = { BTC: "bitcoin", ETH: "ethereum", USDC: "usd-coin" };

/** "BTC=100000,ETH=3000,USDC=1" -> provider that never calls out. */
export function fixedPrices(spec) {
  const map = {};
  for (const part of String(spec || "").split(",")) {
    const [k, v] = part.split("=").map((s) => s && s.trim());
    const n = Number(v);
    if (k && Number.isFinite(n) && n > 0) map[k.toUpperCase()] = n;
  }
  return { source: "fixed", async load() { return (coin) => map[baseTicker(coin)] ?? null; } };
}

export function noPrices() {
  return { source: "none", async load() { return () => null; } };
}

export function webPrices({ fetchImpl = globalThis.fetch, cacheMs = 60000, timeoutMs = 8000 } = {}) {
  let cache = null;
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
