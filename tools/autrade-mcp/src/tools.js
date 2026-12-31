// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The tools the MCP server offers, without the MCP wiring (see server.js).
// Only open_trade can change anything: when the owner has turned trading on
// and every check passes, it takes one offer from the order book with the
// engine's sell (FillOrKill, so nothing is left on the book). Every other
// tool only reads.
import { evaluateDynamicMinimum, pairKey, baseTicker, STATUS } from "./dynamic-minimum.js";
import { KdfError, engineDown } from "./kdf-client.js";

// Trading is on in AuTrade's engine (real networks, real funds). Whether
// this server may open trades is the agent owner's setting
// (AUTRADE_MCP_TRADING=on), off by default. An agent cannot change it.
export const TRADING_ENABLED = true;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export const TAKER_FEE_BPS = 10;
const DECIMAL_RE = /^(?:0|[1-9]\d{0,15})(?:\.\d{1,18})?$/;
/** Reads a number from a plain value or an engine {decimal}/{amount} object; null stays null. */
const num = (x) => (x == null ? null : Number(typeof x === "object" ? x.decimal ?? x.amount : x));
/**
 * A decimal string cut to at most 8 decimal places for reading (the engine
 * can send about 100 digits). Not used for trading: see price_exact.
 * @param {string} s
 * @returns {string}
 */
function displayDecimal(s) {
  const m = /^(-?\d+)(?:\.(\d*))?$/.exec(s);
  if (!m) return s;
  const frac = (m[2] ?? "").slice(0, 8).replace(/0+$/, "");
  return frac ? `${m[1]}.${frac}` : m[1];
}

/** Rounds to d decimals (default 2); null or non-finite gives null. */
const round = (x, d = 2) => (x == null || !Number.isFinite(x) ? null : Math.round(x * 10 ** d) / 10 ** d);

/** Error a tool reports to the agent with a fixed code and optional extra fields. */
export class ToolError extends Error {
  /**
   * @param {string} code Fixed error code such as bad_pair.
   * @param {string} message Text for the agent.
   * @param {object} [extra] More fields added to the error reply.
   */
  constructor(code, message, extra = {}) {
    super(message);
    this.code = code;
    this.extra = extra;
  }
}

/**
 * What this build allows: trading on in the engine, and whether the owner
 * lets open_trade open trades.
 * @param {boolean} [ownerTradingOn] The owner's AUTRADE_MCP_TRADING setting.
 * @returns {object} trading_enabled, code, stage, real_funds, open_trade_enabled and message.
 */
export function tradingStatus(ownerTradingOn = false) {
  return {
    trading_enabled: TRADING_ENABLED,
    code: TRADING_ENABLED ? "trading_enabled" : "trading_disabled",
    stage: "live_real_funds",
    real_funds: TRADING_ENABLED,
    open_trade_enabled: TRADING_ENABLED && ownerTradingOn,
    message: !TRADING_ENABLED
      ? "Trading is off in this build. Balances, the order book and quotes still work."
      : ownerTradingOn
        ? "Trading is on in AuTrade's engine, on real networks, and swaps use real funds. The owner lets open_trade take offers within the per-trade limit. AuTrade's network (seed1.autrade.io and seed2.autrade.io, netid 7979) is running."
        : "Trading is on in AuTrade's engine, on real networks, and swaps use real funds. The owner has not turned on trading for this server (AUTRADE_MCP_TRADING), so open_trade runs the checks and reports them without opening a trade."
  };
}

/**
 * Builds the tool functions over the owner's engine.
 * @param {object} deps kdf (KdfClient), prices (provider), maxTradeUsd (owner's
 *   per-trade limit; without a positive number no trade can open),
 *   tradingOn (owner's switch; without it open_trade never calls sell),
 *   allowedPairs, pollMs and pollTries (for HD balance tasks).
 * @returns {{getStatus, getBalances, getOrderbook, getQuote, openTrade, getTradeStatus}}
 * Security: only open_trade can reach the engine's sell, and only after the
 *   owner's switch, the owner's limit, a USD price and the dynamic minimum
 *   all pass. No tool sends coins to an address or posts a maker order.
 */
export function createTools({ kdf, prices, maxTradeUsd = null, tradingOn = false, allowedPairs = ["BTC/USDC", "ETH/USDC"], pollMs = 500, pollTries = 40 }) {
  const ownerTradingOn = tradingOn === true;
  const limit = Number.isFinite(maxTradeUsd) && maxTradeUsd > 0 ? maxTradeUsd : null;

  /**
   * @param {string} base
   * @param {string} rel
   * @returns {string} Pair name such as "BTC/USDC".
   * @throws {ToolError} bad_pair or pair_not_supported.
   */
  function checkPair(base, rel) {
    if (typeof base !== "string" || typeof rel !== "string" || !base || !rel || base === rel) throw new ToolError("bad_pair", "Give two different coin tickers.");
    const pair = pairKey(base, rel);
    if (!allowedPairs.includes(pair)) throw new ToolError("pair_not_supported", `${pair} is not offered. Pairs: ${allowedPairs.join(", ")}.`);
    return pair;
  }

  /**
   * Tickers of the coins enabled in the engine (v2 call, legacy fallback).
   * @returns {Promise<string[]>}
   * @throws {KdfError} When the engine is unreachable or both calls fail.
   */
  async function enabledCoins() {
    try {
      const r = await kdf.v2("get_enabled_coins");
      return (r?.coins ?? []).map((c) => c.ticker);
    } catch (err) {
      if (!(err instanceof KdfError) || engineDown(err)) throw err;
      const r = await kdf.legacy("get_enabled_coins");
      return (r?.result ?? []).map((c) => c.ticker);
    }
  }

  /**
   * Reads an HD wallet balance with the engine's task API, polling until done.
   * @param {string} coin Ticker.
   * @returns {Promise<{spendable: string, unspendable: string}>}
   * @throws {ToolError} balance_failed or balance_timeout; KdfError from the engine.
   */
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

  /**
   * Balances of all enabled coins. A coin that cannot be read gets an error
   * entry instead of failing the whole call.
   * @returns {Promise<{balances: object[], note?: string}>}
   * @throws {KdfError} When the engine is unreachable.
   */
  async function getBalances() {
    const coins = await enabledCoins();
    const out = [];
    // HD wallets (AuTrade's default) first: my_balance logs an error for
    // them. A single-address wallet refuses the HD task and uses my_balance.
    for (const coin of coins) {
      try {
        out.push({ coin, ...(await hdBalance(coin)), address: null, wallet: "hd" });
      } catch (err) {
        if (err instanceof KdfError && engineDown(err)) throw err;
        try {
          const b = await kdf.legacy("my_balance", { coin });
          out.push({ coin, spendable: String(b.balance), unspendable: String(b.unspendable_balance ?? "0"), address: b.address ?? null });
        } catch (e2) {
          if (e2 instanceof KdfError && engineDown(e2)) throw e2;
          out.push({ coin, error: e2.code || e2.errorType || "balance_failed" });
        }
      }
    }
    return { balances: out, note: coins.length ? undefined : "No coins are enabled in the engine yet." };
  }

  /**
   * Best bids and asks for a pair, sorted best first.
   * @param {object} q base, rel and depth (1..50, default 10).
   * @returns {Promise<object>} pair, base, rel, bids, asks and a note when empty.
   * @throws {ToolError} Pair errors or orderbook_unavailable; KdfError when unreachable.
   */
  async function getOrderbook({ base, rel, depth = 10 }) {
    const pair = checkPair(base, rel);
    const d = Math.max(1, Math.min(50, Number(depth) || 10));
    let ob;
    try {
      ob = await kdf.v2("orderbook", { base, rel });
    } catch (err) {
      if (err instanceof KdfError && !engineDown(err)) throw new ToolError("orderbook_unavailable", err.message);
      throw err;
    }
    // One order book row with price and volumes as strings.
    // One order book row. price is rounded for reading; price_exact is the
    // engine's own fraction, which open_trade sends back so a long or
    // repeating decimal can never round past the maker's price.
    const row = (o) => {
      const dec = String(o.price?.decimal ?? o.price);
      const f = o.price?.fraction;
      return {
        price: displayDecimal(dec),
        price_exact: f && /^\d+$/.test(String(f.numer)) && /^[1-9]\d*$/.test(String(f.denom)) ? { numer: String(f.numer), denom: String(f.denom) } : dec,
        max_volume: displayDecimal(String(o.base_max_volume?.decimal ?? o.base_max_volume ?? "")),
        min_volume: displayDecimal(String(o.base_min_volume?.decimal ?? o.base_min_volume ?? ""))
      };
    };
    const bids = (ob.bids ?? []).map(row).sort((a, b) => Number(b.price) - Number(a.price)).slice(0, d);
    const asks = (ob.asks ?? []).map(row).sort((a, b) => Number(a.price) - Number(b.price)).slice(0, d);
    return {
      pair, base, rel, bids, asks,
      note: bids.length + asks.length === 0 ? "The order book is empty: nobody has posted offers yet. AuTrade's network (netid 7979) is running, and AuTrade's own maker bot is not running yet." : undefined
    };
  }

  /**
   * Full-cost quote for selling volume of base as a taker, from the engine's
   * trade_preimage: exchange fee, network fees, USD totals with the 2x buffer,
   * the dynamic minimum, the owner's limit, and what blocks the trade.
   * @param {object} q base, rel, volume (decimal string) and optional price
   *   (decimal string; defaults to the best bid).
   * @returns {Promise<object>} Quote fields; can_open_now is false in this build.
   * @throws {ToolError} bad_pair, pair_not_supported, bad_volume, bad_price,
   *   no_counter_offer or engine_refused_quote; KdfError when unreachable.
   */
  async function getQuote({ base, rel, volume, price = null }) {
    const pair = checkPair(base, rel);
    if (typeof volume !== "string" || !DECIMAL_RE.test(volume) || !(Number(volume) > 0)) throw new ToolError("bad_volume", "volume must be a positive decimal string in whole coins, like \"0.01\".");
    if (price != null && (typeof price !== "string" || !DECIMAL_RE.test(price) || !(Number(price) > 0))) throw new ToolError("bad_price", "price must be a positive decimal string.");

    let usedPrice = price;
    let exactPrice = price;
    let priceSource = "given";
    if (usedPrice == null) {
      const ob = await getOrderbook({ base, rel, depth: 1 });
      if (!ob.bids.length) throw new ToolError("no_counter_offer", "No one is buying in the order book, so there is no price to quote. Pass a price to see fees at that price.");
      usedPrice = ob.bids[0].price;
      exactPrice = ob.bids[0].price_exact;
      priceSource = "best_bid";
    }

    let pre;
    try {
      pre = await kdf.v2("trade_preimage", { base, rel, swap_method: "sell", volume, price: exactPrice });
    } catch (err) {
      if (err instanceof KdfError && !engineDown(err)) {
        throw new ToolError("engine_refused_quote", err.message, { engine_error_type: err.errorType, engine_error_data: err.data });
      }
      throw err;
    }

    // Engine fee object -> {coin, amount as a number}, or null.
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
    if (!ownerTradingOn) blockedBy.push("trading_off_by_owner");

    return {
      pair,
      sell: { coin: base, amount: volume },
      receive_estimate: { coin: rel, amount: String(round(Number(volume) * Number(usedPrice), 8)) },
      price: { value: usedPrice, exact: exactPrice, unit: `${baseTicker(rel)} per ${baseTicker(base)}`, source: priceSource },
      exchange_fee: exchangeFee ? { ...exchangeFee, usd: round(dm.exchangeFeeUsd), rate_bps: TAKER_FEE_BPS, effective_rate_bps: exchangeFee.coin === base ? round((exchangeFee.amount / Number(volume)) * 10000) : null, refundable: false } : null,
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
      trading_status: tradingStatus(ownerTradingOn)
    };
  }

  /**
   * Runs the same checks as getQuote. When none blocks the trade, takes the
   * offer with the engine's sell at the quoted price as FillOrKill: it either
   * matches an offer now or is cancelled, and never stays on the book.
   * @param {object} args Same as getQuote.
   * @returns {Promise<object>} opened (true with uuid, or false with
   *   blocked_by and message), and the quote it was based on.
   * @throws Same as getQuote; ToolError engine_refused_trade when the engine
   *   refuses the sell; KdfError when the engine cannot be used.
   */
  async function openTrade(args) {
    const q = await getQuote(args);
    if (q.blocked_by.length) {
      const b = q.blocked_by;
      return {
        opened: false,
        blocked_by: b,
        message: b.includes("over_trade_limit")
          ? `This trade is $${q.trade_usd}, above the owner's per-trade limit of $${limit}. Ask the owner.`
          : b.includes("no_limit_set")
            ? "The owner has not set a per-trade limit (AUTRADE_MCP_MAX_TRADE_USD), so no trade can be opened."
            : b.includes("price_unavailable")
              ? "No USD price is available, so the limit and the minimum cannot be checked and no trade can be opened."
              : b.includes("below_dynamic_minimum") || b.includes("fee_too_high")
                ? `This trade is below the minimum of $${q.dynamic_minimum.minimum_usd} right now, because network fees would take too large a share.`
                : tradingStatus(ownerTradingOn).message,
        quote: q
      };
    }
    let r;
    try {
      r = await kdf.legacy("sell", { base: args.base, rel: args.rel, volume: args.volume, price: q.price.exact, order_type: { type: "FillOrKill" } });
    } catch (err) {
      if (err instanceof KdfError && !engineDown(err)) throw new ToolError("engine_refused_trade", err.message, { engine_error_type: err.errorType });
      throw err;
    }
    const uuid = r?.result?.uuid ?? null;
    if (!uuid) throw new ToolError("engine_refused_trade", "The engine did not return a trade id.");
    return {
      opened: true,
      uuid,
      message: "The order was sent as FillOrKill. If an offer matches, the swap starts within about a minute; if none does, it is cancelled and nothing is paid. Follow it with get_trade_status.",
      quote: q
    };
  }

  /**
   * Where one trade stands. A swap is read from the engine's my_swap_status.
   * Before a maker answers there is no swap yet, only the taker order: then
   * order_status tells whether it is still looking for a match ("matching")
   * or was cancelled because no offer matched ("not_matched", nothing paid).
   * @param {object} q uuid of the trade, as open_trade returned it.
   * @returns {Promise<object>} uuid, state (matching, not_matched, running,
   *   finished or failed), the coins and amounts, the events so far, and the
   *   last event.
   * @throws {ToolError} bad_uuid; KdfError when the engine cannot be used.
   */
  async function getTradeStatus({ uuid }) {
    if (typeof uuid !== "string" || !UUID_RE.test(uuid)) throw new ToolError("bad_uuid", "uuid must be the id open_trade returned.");
    let r;
    try {
      r = await kdf.legacy("my_swap_status", { params: { uuid } });
    } catch (err) {
      if (!(err instanceof KdfError) || engineDown(err)) throw err;
      let order = null;
      try {
        order = (await kdf.legacy("order_status", { uuid }))?.order ?? null;
      } catch (e2) {
        if (!(e2 instanceof KdfError) || engineDown(e2)) throw e2;
      }
      return order
        ? { uuid, state: "matching", last_event: null, events: [], message: "The order is still looking for a matching offer. A FillOrKill order is cancelled by itself if none answers." }
        : { uuid, state: "not_matched", last_event: null, events: [], message: "No offer matched, so the FillOrKill order was cancelled. No swap started and nothing was paid." };
    }
    const sw = r?.result ?? {};
    const events = (sw.events ?? []).map((e) => e?.event?.type).filter(Boolean);
    const errorEvents = new Set(sw.error_events ?? []);
    const failedAt = events.find((e) => errorEvents.has(e)) ?? null;
    const last = events[events.length - 1] ?? null;
    const state = failedAt ? "failed" : last === "Finished" ? "finished" : "running";
    const mi = sw.my_info ?? {};
    return {
      uuid,
      type: sw.type ?? null,
      state,
      failed_at: failedAt,
      sent: { coin: mi.my_coin ?? null, amount: mi.my_amount != null ? String(mi.my_amount) : null },
      received: { coin: mi.other_coin ?? null, amount: mi.other_amount != null ? String(mi.other_amount) : null },
      last_event: last,
      events,
      note: state === "failed" ? "The swap failed. Funds already locked return by themselves after the time-lock; the exchange fee and network fees already paid are not refunded." : undefined
    };
  }

  /**
   * Trading status, whether the engine answers (with its version), the
   * owner's limit, pairs and fee rates.
   * @returns {Promise<object>} Never throws: an unreachable engine shows as reachable false.
   */
  async function getStatus() {
    let engine;
    try {
      const v = await kdf.legacy("version");
      engine = { reachable: true, version: v.result ?? null };
    } catch (err) {
      engine = { reachable: false, configured: kdf.configured !== false, error: err.message };
    }
    return {
      trading_status: tradingStatus(ownerTradingOn),
      engine,
      per_trade_limit_usd: limit,
      pairs: allowedPairs,
      taker_fee_bps: TAKER_FEE_BPS,
      maker_fee_bps: 0,
      au_discount: "0.05% for a taker whose engine holds a valid AU attestation (autrade_set_au_attestation); otherwise 0.10%",
      price_source: prices.source
    };
  }

  return { getStatus, getBalances, getOrderbook, getQuote, openTrade, getTradeStatus };
}

export { STATUS };
