// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// TEST ONLY: a mock of the swap engine (KDF) RPC, with response shapes taken
// from the app's own models (trade_preimage, orderbook, my_balance,
// get_enabled_coins, task::account_balance).
import http from "node:http";

/**
 * TEST ONLY. Starts a mock swap engine RPC on a random local port.
 * @param {object} [opts] userpass, bids and asks (prices), spike (multiplies
 *   network fees, to test high-fee cases).
 * @returns {Promise<{state: object, url: string, userpass: string, close: function(): Promise<void>}>}
 */
export async function startMockKdf({ userpass = "test-pass", bids = [], asks = [], spike = 1 } = {}) {
  const state = { bids, asks, spike, calls: [] };
  /** Fee object in the engine's trade_preimage format. */
  const priceObj = (p) => (typeof p === "object" ? { decimal: p.decimal, fraction: { numer: p.numer, denom: p.denom } } : { decimal: String(p) });
  const fee = (coin, amount) => ({ coin, amount: String(amount), amount_fraction: { numer: "1", denom: "1" }, paid_from_trading_vol: false });
  const handlers = {
    version: () => ({ result: "autrade-test", datetime: "2026-12-21" }),
    get_enabled_coins: (req) => (req.mmrpc === "2.0"
      ? { mmrpc: "2.0", result: { coins: [{ ticker: "BTC-segwit" }, { ticker: "ETH" }, { ticker: "USDC-ERC20" }] } }
      : { result: [] }),
    my_balance: (req) => {
      if (req.coin === "BTC-segwit") return { address: "bc1qtestaddress", balance: "0.05", unspendable_balance: "0", coin: "BTC-segwit" };
      return { error: "my_balance is not supported for HD wallets", error_type: "Internal" };
    },
    "task::account_balance::init": (req) => (req.params.coin === "BTC-segwit"
      ? { mmrpc: "2.0", error: "Coin is activated with a single-address wallet", error_type: "CoinIsActivatedNotWithHDWallet" }
      : { mmrpc: "2.0", result: { task_id: 7 } }),
    "task::account_balance::status": (req) => {
      state.polls = (state.polls || 0) + 1;
      if (state.polls % 2 === 1) return { mmrpc: "2.0", result: { status: "InProgress", details: "RequestingAccountBalance" } };
      return { mmrpc: "2.0", result: { status: "Ok", details: { account_index: 0, derivation_path: "m/44'/60'/0'", total_balance: { [state.lastCoin]: { spendable: state.lastCoin === "ETH" ? "1.5" : "250", unspendable: "0" } }, addresses: [] } } };
    },
    orderbook: (req) => ({
      mmrpc: "2.0",
      result: {
        base: req.params.base, rel: req.params.rel, num_bids: state.bids.length, num_asks: state.asks.length, timestamp: 1,
        // A price is a number, or {decimal, numer, denom} like the engine's
        // exact fraction next to its long decimal.
        bids: state.bids.map((p) => ({ coin: req.params.base, price: priceObj(p), base_max_volume: { decimal: "1" }, base_min_volume: { decimal: "0.0001" } })),
        asks: state.asks.map((p) => ({ coin: req.params.base, price: priceObj(p), base_max_volume: { decimal: "1" }, base_min_volume: { decimal: "0.0001" } }))
      }
    }),
    sell: (req) => {
      state.sells = [...(state.sells ?? []), { base: req.base, rel: req.rel, volume: req.volume, price: req.price, order_type: req.order_type }];
      if (state.sellError) return { error: state.sellError, error_type: "Internal" };
      return { result: { uuid: "5b1f2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d", base: req.base, rel: req.rel, method: "request" } };
    },
    order_status: (req) => (state.orderOpen
      ? { type: "Taker", order: { request: { uuid: req.uuid }, order_type: { type: "FillOrKill" } } }
      : { error: `Order with uuid ${req.uuid} is not found`, error_type: "Internal" }),
    my_swap_status: (req) => {
      const uuid = req.params?.uuid;
      if (state.noSwap || uuid !== "5b1f2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d") return { error: `swap ${uuid} not found`, error_type: "NoSwapWithUuid" };
      const types = state.swapEvents ?? ["Started", "Negotiated", "TakerFeeSent"];
      return { result: { type: "Taker", uuid, events: types.map((t, i) => ({ timestamp: i, event: { type: t, data: {} } })), error_events: ["StartFailed", "NegotiateFailed", "TakerFeeSendFailed", "MakerPaymentValidateFailed", "TakerPaymentTransactionFailed", "MakerPaymentSpendFailed", "TakerPaymentRefunded"], success_events: ["Started", "Negotiated", "TakerFeeSent", "MakerPaymentReceived", "TakerPaymentSent", "MakerPaymentSpent", "Finished"], my_info: { my_coin: "ETH", other_coin: "USDC-ERC20", my_amount: "0.1", other_amount: "300", started_at: 1 } } };
    },
    trade_preimage: (req) => {
      const { base, rel, volume } = req.params;
      const v = Number(volume);
      if (base === "BTC-segwit" && v < 0.0001) return { mmrpc: "2.0", error: "The volume 0.00005 is too low, min 0.0001", error_type: "VolumeTooLow", error_data: { coin: base, volume, threshold: "0.0001" } };
      const s = state.spike;
      const isBtc = base === "BTC-segwit";
      return {
        mmrpc: "2.0",
        result: {
          base_coin_fee: fee(base, isBtc ? 0.00002 * s : 0.00001 * s),
          rel_coin_fee: fee("ETH", isBtc ? 0.0003 * s : 0),
          taker_fee: fee(base, Math.max(v * 0.001, isBtc ? 0.00001 : 0)),
          fee_to_send_taker_fee: fee(base, isBtc ? 0.00002 * s : 0),
          total_fees: []
        }
      };
    }
  };
  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (c) => (body += c));
    req.on("end", () => {
      const j = JSON.parse(body);
      state.calls.push(j.method);
      if (j.userpass !== userpass) { res.writeHead(401); res.end(JSON.stringify({ error: "Userpass is invalid!" })); return; }
      if (j.method === "task::account_balance::init") state.lastCoin = j.params.coin;
      const h = handlers[j.method];
      const out = h ? h(j) : { error: `No such method: ${j.method}`, error_type: "NoSuchMethod" };
      res.writeHead(out.error ? 500 : 200, { "Content-Type": "application/json" });
      res.end(JSON.stringify(out));
    });
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  return { state, url: `http://127.0.0.1:${server.address().port}`, userpass, close: () => new Promise((r) => server.close(r)) };
}
