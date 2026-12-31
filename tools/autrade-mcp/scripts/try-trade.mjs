#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Lets an owner try one trade through the MCP server exactly as an agent
// would: it starts src/index.js over stdio with the owner's settings (the
// AUTRADE_* environment), shows status, balances, the order book and the
// quote, and opens the trade only after the owner types YES. Then it follows
// the swap with get_trade_status until it finishes or fails.
//
//   AUTRADE_KDF_RPC_URL=http://127.0.0.1:7790 AUTRADE_KDF_USERPASS_FILE=~/.autrade-engine/userpass \
//   AUTRADE_MCP_MAX_TRADE_USD=20 AUTRADE_MCP_TRADING=on \
//   node scripts/try-trade.mjs --sell ETH --for USDC-ERC20 --volume 0.003 [--price 3000]
//
// Real funds when trading is on. Exit code: 0 finished, 1 failed or still
// running, 2 not opened or not matched (nothing paid).
import { createInterface } from "node:readline/promises";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const POLL_MS = Number(process.env.AUTRADE_TRY_POLL_MS || 15000);
const MAX_POLLS = Number(process.env.AUTRADE_TRY_MAX_POLLS || 480);

/**
 * Reads --sell, --for, --volume and --price.
 * @param {string[]} argv
 * @returns {{base: string, rel: string, volume: string, price?: string}}
 */
function parseArgs(argv) {
  const a = {};
  for (let i = 0; i < argv.length; i += 2) a[argv[i].replace(/^--/, "")] = argv[i + 1];
  if (!a.sell || !a.for || !a.volume) {
    console.error("Usage: node scripts/try-trade.mjs --sell ETH --for USDC-ERC20 --volume 0.003 [--price 3000]");
    process.exit(2);
  }
  return { base: a.sell, rel: a.for, volume: a.volume, ...(a.price ? { price: a.price } : {}) };
}

/**
 * Calls one tool and returns its structured result, or prints its error and
 * exits with code 2.
 * @param {Client} client
 * @param {string} name
 * @param {object} [args]
 * @returns {Promise<object>}
 */
async function call(client, name, args = {}) {
  const r = await client.callTool({ name, arguments: args });
  if (r.isError) {
    console.error(`${name}: ${r.content?.[0]?.text}`);
    process.exit(2);
  }
  return r.structuredContent;
}

/**
 * Runs the whole check: status, balances, order book, quote, YES, open, follow.
 * @returns {Promise<number>} The exit code.
 */
async function main() {
  const trade = parseArgs(process.argv.slice(2));
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => k.startsWith("AUTRADE_") || k === "PATH" || k === "HOME"));
  const transport = new StdioClientTransport({ command: process.execPath, args: [fileURLToPath(new URL("../src/index.js", import.meta.url))], env, stderr: "inherit" });
  const client = new Client({ name: "autrade-try-trade", version: "1.0.0" });
  await client.connect(transport);
  try {
    const s = await call(client, "get_status");
    console.log(`Engine: ${s.engine.reachable ? s.engine.version : "not reachable"}`);
    console.log(`Trading by this server: ${s.trading_status.open_trade_enabled ? "on" : "off"}; per-trade limit: ${s.per_trade_limit_usd == null ? "none" : "$" + s.per_trade_limit_usd}`);
    const b = await call(client, "get_balances");
    for (const x of b.balances) console.log(`  ${x.coin}: ${x.spendable ?? x.error}`);
    const ob = await call(client, "get_orderbook", { base: trade.base, rel: trade.rel, depth: 3 });
    console.log(`Best bids for ${trade.base}: ${ob.bids.map((r) => r.price).join(", ") || "none"}`);
    const q = await call(client, "get_quote", trade);
    console.log(`\nSell ${q.sell.amount} ${q.sell.coin} at ${q.price.value} ${q.price.unit} (${q.price.source}), about $${q.trade_usd}`);
    console.log(`  receive about ${q.receive_estimate.amount} ${q.receive_estimate.coin}`);
    console.log(`  exchange fee ${q.exchange_fee?.amount} ${q.exchange_fee?.coin} ($${q.exchange_fee?.usd}, ${q.exchange_fee?.effective_rate_bps} bps, not refunded)`);
    console.log(`  network fees $${q.network_fees_usd}; total cost up to $${q.total_cost_up_to_usd}`);
    console.log(`  minimum right now $${q.dynamic_minimum.minimum_usd}`);
    if (q.blocked_by.length) {
      console.log(`\nNot opened. Blocked by: ${q.blocked_by.join(", ")}`);
      return 2;
    }
    const rl = createInterface({ input: process.stdin, output: process.stdout });
    const ans = (await rl.question("\nReal funds. Type YES to open this trade: ")).trim();
    rl.close();
    if (ans !== "YES") {
      console.log("Not opened.");
      return 2;
    }
    const o = await call(client, "open_trade", trade);
    if (!o.opened) {
      console.log(`Not opened: ${o.message}`);
      return 2;
    }
    console.log(`Opened: ${o.uuid}\nFollowing the swap (this can take a while)...`);
    let last = null;
    for (let i = 0; i < MAX_POLLS; i++) {
      const t = await client.callTool({ name: "get_trade_status", arguments: { uuid: o.uuid } });
      const st = t.structuredContent;
      const now = st ? `${st.state}: ${st.last_event ?? "waiting for an offer to answer"}` : null;
      if (now && now !== last) {
        last = now;
        console.log(`  ${new Date().toISOString().slice(11, 19)} ${now}`);
      }
      if (st?.state === "finished") {
        console.log(`Finished: sent ${st.sent.amount} ${st.sent.coin}, received ${st.received.amount} ${st.received.coin}.`);
        return 0;
      }
      if (st?.state === "failed") {
        console.log(`Failed at ${st.failed_at}. ${st.note}`);
        return 1;
      }
      if (st?.state === "not_matched") {
        console.log(`Not matched: ${st.message}`);
        return 2;
      }
      await new Promise((r) => setTimeout(r, POLL_MS));
    }
    console.log(`Still running. Check later with get_trade_status, uuid ${o.uuid}.`);
    return 1;
  } finally {
    await client.close();
  }
}

main().then((code) => process.exit(code), (e) => {
  console.error(`try-trade: ${e.message}`);
  process.exit(1);
});
