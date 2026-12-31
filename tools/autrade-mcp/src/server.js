// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// MCP wiring for the AuTrade tools.
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { z } from "zod";
import { ToolError } from "./tools.js";

const ticker = z.string().min(1).max(32).regex(/^[A-Za-z0-9-]+$/);
const decimal = z.string().max(40);

/**
 * Turns a tool function into an MCP handler: the result is sent as JSON text
 * and structured content; an error becomes an isError reply with a code and
 * message instead of a thrown exception.
 * @param {function(object): Promise<object>} fn Tool function.
 * @returns {function(object): Promise<object>} MCP tool handler.
 */
function wrap(fn) {
  return async (args) => {
    try {
      const out = await fn(args ?? {});
      return { content: [{ type: "text", text: JSON.stringify(out, null, 2) }], structuredContent: out };
    } catch (err) {
      const body = err instanceof ToolError ? { error: err.code, message: err.message, ...err.extra } : { error: err.errorType || "internal_error", message: err.message };
      return { isError: true, content: [{ type: "text", text: JSON.stringify(body, null, 2) }] };
    }
  };
}

/**
 * Registers the six AuTrade tools (get_status, get_balances, get_orderbook,
 * get_quote, open_trade, get_trade_status) with input checks. All but
 * open_trade are marked read-only.
 * @param {object} tools Result of createTools().
 * @param {object} [opts] version reported to clients (index.js passes the
 *   package.json version; default "0.0.0").
 * @returns {McpServer} Not yet connected to a transport.
 */
export function buildMcpServer(tools, { version = "0.0.0" } = {}) {
  const mcp = new McpServer({ name: "autrade-local", version });
  const ro = { readOnlyHint: true, openWorldHint: false };

  mcp.registerTool("get_status", {
    title: "AuTrade status",
    description: "Whether trading is on, whether the local swap engine answers, the owner's per-trade limit in USD, pairs and fees.",
    annotations: ro
  }, wrap(() => tools.getStatus()));

  mcp.registerTool("get_balances", {
    title: "Wallet balances",
    description: "Balances of the coins enabled in the owner's local swap engine. Amounts are decimal strings in whole coins.",
    annotations: ro
  }, wrap(() => tools.getBalances()));

  mcp.registerTool("get_orderbook", {
    title: "Order book",
    description: "Best bids (buyers of base) and asks (sellers of base) for a pair, from the local engine. Prices are in rel per base.",
    inputSchema: { base: ticker.describe("Coin ticker, e.g. BTC-segwit or ETH"), rel: ticker.describe("Coin ticker, e.g. USDC-ERC20"), depth: z.number().int().min(1).max(50).optional() },
    annotations: ro
  }, wrap((a) => tools.getOrderbook(a)));

  mcp.registerTool("get_quote", {
    title: "Quote with total cost",
    description: "Quote for selling `volume` of `base` for `rel` as a taker: exchange fee as the engine computes it (0.10%, or 0.05% when the engine holds a valid AU attestation; not refunded if the swap fails), every network fee, the total cost 'up to' in USD with a 2x buffer, the dynamic minimum, and whether the owner's per-trade limit allows it. Without `price` it uses the best bid.",
    inputSchema: { base: ticker, rel: ticker, volume: decimal.describe("Amount of base to sell, whole coins, e.g. \"0.01\""), price: decimal.optional().describe("Price in rel per base") },
    annotations: ro
  }, wrap((a) => tools.getQuote(a)));

  mcp.registerTool("open_trade", {
    title: "Open a trade (real funds)",
    description: "Sells `volume` of `base` for `rel` as a taker, at `price` or the best bid, as FillOrKill: it matches an offer now or is cancelled. It runs only when the owner has turned trading on and the trade is within the owner's per-trade limit, has a USD price and is above the dynamic minimum; otherwise it reports what blocks it. Real funds: the exchange fee and network fees are not refunded if the swap fails.",
    inputSchema: { base: ticker, rel: ticker, volume: decimal.describe("Amount of base to sell, whole coins"), price: decimal.optional().describe("Lowest price you accept, in rel per base") },
    annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false, openWorldHint: true }
  }, wrap((a) => tools.openTrade(a)));

  mcp.registerTool("get_trade_status", {
    title: "Trade status",
    description: "Where a trade opened by open_trade stands: matching (waiting for an offer), not_matched (cancelled, nothing paid), running, finished or failed, with the coins, amounts and events so far.",
    inputSchema: { uuid: z.string().max(64).describe("The uuid open_trade returned") },
    annotations: ro
  }, wrap((a) => tools.getTradeStatus(a)));

  return mcp;
}
