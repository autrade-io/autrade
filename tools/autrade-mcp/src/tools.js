// The tools the MCP server offers, without the MCP wiring (see server.js).
// Read-only against the engine. open_trade never calls the engine in this
// version: it runs the owner's limit and the dynamic minimum, then reports
// that opening trades is not released yet.
import { evaluateDynamicMinimum, pairKey, baseTicker, STATUS } from "./dynamic-minimum.js";
import { KdfError } from "./kdf-client.js";

// Trading is on in AuTrade's engine (a preview on real networks with real
// funds), but this server does not open trades yet. Turning that on needs a
// code change here, tests against a real engine, and the project owner's
// go-ahead. It is not a setting an agent can change.
export const TRADING_ENABLED = true;
export const OPEN_TRADE_ENABLED = false;

export const TAKER_FEE_BPS = 10;
const DECIMAL_RE = /^(?:0|[1-9]\d{0,15})(?:\.\d{1,18})?$/;
const num = (x) => (x == null ? null : Number(typeof x === "object" ? x.decimal ?? x.amount : x));
const round = (x, d = 2) => (x == null || !Number.isFinite(x) ? null : Math.round(x * 10 ** d) / 10 ** d);

export class ToolError extends Error {
  constructor(code, message, extra = {}) {
    super(message);
    this.code = code;
    this.extra = extra;
  }
}

export function tradingStatus() {
  return {
    trading_enabled: TRADING_ENABLED,
    code: TRADING_ENABLED ? "trading_enabled" : "trading_disabled",
    stage: "preview_real_funds",
    real_funds: TRADING_ENABLED,
    open_trade_enabled: OPEN_TRADE_ENABLED,
    message: TRADING_ENABLED
      ? "Preview on real networks: trading is on in AuTrade's engine and swaps use real funds, so use small amounts only. AuTrade's network (seed1.autrade.io and seed2.autrade.io, netid 7979) is running. This MCP server does not open trades yet: open_trade runs the checks and reports them."
      : "Trading is off in this build. Balances, the order book and quotes still work."
  };
}

export function createTools({ kdf, prices, maxTradeUsd = null, allowedPairs = ["BTC/USDC", "ETH/USDC"], pollMs = 500, pollTries = 40 }) {
  const limit = Number.isFinite(maxTradeUsd) && maxTradeUsd > 0 ? maxTradeUsd : null;

  function checkPair(base, rel) {
    if (typeof base !== "string" || typeof rel !== "string" || !base || !rel || base === rel) throw new ToolError("bad_pair", "Give two different coin tickers.");
    const pair = pairKey(base, rel);
    if (!allowedPairs.includes(pair)) throw new ToolError("pair_not_supported", `${pair} is not offered. Pairs: ${allowedPairs.join(", ")}.`);
    return pair;
  }

  async function enabledCoins() {
    try {
      const r = await kdf.v2("get_enabled_coins");
      return (r?.coins ?? []).map((c) => c.ticker);
    } catch (err) {
      if (!(err instanceof KdfError) || err.errorType === "EngineUnreachable") throw err;
      const r = await kdf.legacy("get_enabled_coins");
      return (r?.result ?? []).map((c) => c.ticker);
    }
  }

  async function hdBalance(coin) {
    const init = await kdf.v2("task::account_balance::init", { coin, account_index: 0 });
    for (let i = 0; i < pollTries; i++) {
      const st = await kdf.v2("task::account_balance::status", { task_id: init.task_id, forget_if_finished: true });
      if (st.status === "Ok") {
        const tb = st.details?.total_balance?.[coin] ?? {};
        return { spendable: String(tb.spendable ?? "0"), unspendable: String(tb.unspendable ?? "0") };
      }
      if (st.status === "Error") throw new ToolError("balance_failed", `The engine could not read the ${coin} balance.`);
      await new Promise((r) => setTimeout(r, pollMs));
    }
    throw new ToolError("balance_timeout", `The engine took too long to read the ${coin} balance.`);
  }

  async function getBalances() {
    const coins = await enabledCoins();
    const out = [];
    for (const coin of coins) {
      try {
        const b = await kdf.legacy("my_balance", { coin });
        out.push({ coin, spendable: String(b.balance), unspendable: String(b.unspendable_balance ?? "0"), address: b.address ?? null });
      } catch (err) {
        if (!(err instanceof KdfError) || err.errorType === "EngineUnreachable") throw err;
        try {
          out.push({ coin, ...(await hdBalance(coin)), address: null, wallet: "hd" });
        } catch (e2) {
          out.push({ coin, error: e2.code || "balance_failed" });
        }
      }
    }
    return { balances: out, note: coins.length ? undefined : "No coins are enabled in the engine yet." };
  }

  async function getOrderbook({ base, rel, depth = 10 }) {
    const pair = checkPair(base, rel);
    const d = Math.max(1, Math.min(50, Number(depth) || 10));
    let ob;
    try {
      ob = await kdf.v2("orderbook", { base, rel });
    } catch (err) {
      if (err instanceof KdfError && err.errorType !== "EngineUnreachable") throw new ToolError("orderbook_unavailable", err.message);
      throw err;
    }
    const row = (o) => ({ price: String(o.price?.decimal ?? o.price), max_volume: String(o.base_max_volume?.decimal ?? o.base_max_volume ?? ""), min_volume: String(o.base_min_volume?.decimal ?? o.base_min_volume ?? "") });
    const bids = (ob.bids ?? []).map(row).sort((a, b) => Number(b.price) - Number(a.price)).slice(0, d);
    const asks = (ob.asks ?? []).map(row).sort((a, b) => Number(a.price) - Number(b.price)).slice(0, d);
    return {
      pair, base, rel, bids, asks,
      note: bids.length + asks.length === 0 ? "The order book is empty: nobody has posted offers yet. AuTrade's network (netid 7979) is running, and AuTrade's own maker bot is not running yet." : undefined
    };
  }

  async function getQuote({ base, rel, volume, price = null }) {
    const pair = checkPair(base, rel);
    if (typeof volume !== "string" || !DECIMAL_RE.test(volume) || !(Number(volume) > 0)) throw new ToolError("bad_volume", "volume must be a positive decimal string in whole coins, like \"0.01\".");
    if (price != null && (typeof price !== "string" || !DECIMAL_RE.test(price) || !(Number(price) > 0))) throw new ToolError("bad_price", "price must be a positive decimal string.");

    let usedPrice = price;
    let priceSource = "given";
    if (usedPrice == null) {
      const ob = await getOrderbook({ base, rel, depth: 1 });
      if (!ob.bids.length) throw new ToolError("no_counter_offer", "No one is buying in the order book, so there is no price to quote. Pass a price to see fees at that price.");
      usedPrice = ob.bids[0].price;
      priceSource = "best_bid";
    }

    let pre;
    try {
      pre = await kdf.v2("trade_preimage", { base, rel, swap_method: "sell", volume, price: usedPrice });
    } catch (err) {
      if (err instanceof KdfError && err.errorType !== "EngineUnreachable") {
        throw new ToolError("engine_refused_quote", err.message, { engine_error_type: err.errorType, engine_error_data: err.data });
      }
      throw err;
    }

    const fee = (f) => (f ? { coin: f.coin, amount: num(f.amount) } : null);
    const networkFees = [fee(pre.base_coin_fee), fee(pre.rel_coin_fee), fee(pre.fee_to_send_taker_fee)].filter(Boolean);
    const exchangeFee = fee(pre.taker_fee);
    const usd = await prices.load();
    const dm = evaluateDynamicMinimum({ sellCoin: base, buyCoin: rel, sellAmount: Number(volume), networkFees, usdPrice: usd, exchangeFee });

    const withinLimit = limit == null || dm.tradeUsd == null ? null : dm.tradeUsd <= limit;
    const blockedBy = [];
    if (!dm.allowsTrade) blockedBy.push(dm.status);
    if (limit == null) blockedBy.push("no_limit_set");
    else if (withinLimit === false) blockedBy.push("over_trade_limit");
    if (!TRADING_ENABLED) blockedBy.push("trading_disabled");
    if (!OPEN_TRADE_ENABLED) blockedBy.push("open_trade_not_released");

    return {
      pair,
      sell: { coin: base, amount: volume },
      receive_estimate: { coin: rel, amount: String(round(Number(volume) * Number(usedPrice), 8)) },
      price: { value: usedPrice, unit: `${baseTicker(rel)} per ${baseTicker(base)}`, source: priceSource },
      exchange_fee: exchangeFee ? { ...exchangeFee, usd: round(dm.exchangeFeeUsd), rate_bps: TAKER_FEE_BPS, refundable: false } : null,
      network_fees: networkFees.map((f) => ({ ...f, usd: round(f.amount * (usd(f.coin) ?? NaN)) })),
      network_fees_usd: round(dm.networkFeesUsd),
      network_fees_up_to_usd: round(dm.networkFeesUpToUsd),
      total_cost_up_to_usd: round(dm.totalCostUpToUsd),
      trade_usd: round(dm.tradeUsd),
      dynamic_minimum: { status: dm.status, minimum_usd: round(dm.minimumUsd), floor_usd: dm.floorUsd, rule: "max(engine minimum, pair floor, network fees x 2 / 2%)" },
      per_trade_limit_usd: limit,
      within_limit: withinLimit,
      can_open_now: blockedBy.length === 0,
      blocked_by: blockedBy,
      price_source: prices.source,
      trading_status: tradingStatus()
    };
  }

  async function openTrade(args) {
    const q = await getQuote(args);
    // Never calls the engine's sell/buy in this build.
    return {
      opened: false,
      blocked_by: q.blocked_by,
      message: q.blocked_by.includes("over_trade_limit")
        ? `This trade is $${q.trade_usd}, above the owner's per-trade limit of $${limit}. Ask the owner.`
        : q.blocked_by.includes("no_limit_set")
          ? "The owner has not set a per-trade limit (AUTRADE_MCP_MAX_TRADE_USD), so no trade can be opened."
          : tradingStatus().message,
      quote: q
    };
  }

  async function getStatus() {
    let engine;
    try {
      const v = await kdf.legacy("version");
      engine = { reachable: true, version: v.result ?? null };
    } catch (err) {
      engine = { reachable: false, error: err.message };
    }
    return {
      trading_status: tradingStatus(),
      engine,
      per_trade_limit_usd: limit,
      pairs: allowedPairs,
      taker_fee_bps: TAKER_FEE_BPS,
      maker_fee_bps: 0,
      au_discount: "0.05% for a taker whose engine holds a valid AU attestation (autrade_set_au_attestation); otherwise 0.10%",
      price_source: prices.source
    };
  }

  return { getStatus, getBalances, getOrderbook, getQuote, openTrade };
}

export { STATUS };
