#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Runs the AuTrade MCP server over stdio, next to the owner's own swap engine.
//
// Settings (environment, set by the owner, not by the agent):
//   AUTRADE_KDF_RPC_URL        engine RPC, default http://127.0.0.1:7783 (must be this machine)
//   AUTRADE_KDF_USERPASS_FILE  file holding the engine RPC password (or AUTRADE_KDF_USERPASS);
//                              without it the server still starts and lists its tools,
//                              and every engine call fails with EngineNotConfigured
//   AUTRADE_MCP_MAX_TRADE_USD  per-trade limit in USD; without it no trade can be opened
//   AUTRADE_MCP_TRADING        "on" lets open_trade take offers (real funds); default off
//   AUTRADE_PRICES             "web" (Binance, CoinGecko backup; default), "none",
//                              or fixed prices like "BTC=100000,ETH=3000,USDC=1"
import { readFileSync } from "node:fs";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { KdfClient, unconfiguredKdf } from "./kdf-client.js";
import { createTools } from "./tools.js";
import { buildMcpServer } from "./server.js";
import { fixedPrices, noPrices, webPrices } from "./prices.js";

const { version } = JSON.parse(readFileSync(new URL("../package.json", import.meta.url), "utf8"));

/**
 * Reads the owner's settings (listed above), builds the engine client, the
 * price provider and the tools, and serves them over stdio.
 * @returns {Promise<void>} Resolves once the transport is connected.
 * @throws {Error} When the password file cannot be read or the engine URL is
 *   not on this machine. The password is never printed.
 */
function main() {
  const env = process.env;
  const url = env.AUTRADE_KDF_RPC_URL || "http://127.0.0.1:7783";
  const userpass = env.AUTRADE_KDF_USERPASS_FILE ? readFileSync(env.AUTRADE_KDF_USERPASS_FILE, "utf8").trim() : env.AUTRADE_KDF_USERPASS;
  // No password yet (for example a directory listing the tools): start
  // anyway, refuse every engine call. A bad URL still stops the start.
  const kdf = userpass ? new KdfClient({ url, userpass }) : unconfiguredKdf(url);
  const p = env.AUTRADE_PRICES || "web";
  const prices = p === "web" ? webPrices() : p === "none" ? noPrices() : fixedPrices(p);
  const maxTradeUsd = env.AUTRADE_MCP_MAX_TRADE_USD ? Number(env.AUTRADE_MCP_MAX_TRADE_USD) : null;
  const tradingOn = /^(on|true|1|yes)$/i.test(String(env.AUTRADE_MCP_TRADING || "").trim());
  const tools = createTools({ kdf, prices, maxTradeUsd, tradingOn });
  return buildMcpServer(tools, { version }).connect(new StdioServerTransport());
}

main().catch((e) => {
  console.error(`autrade-mcp: ${e.message}`);
  process.exit(1);
});
