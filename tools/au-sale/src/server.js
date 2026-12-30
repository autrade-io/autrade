#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// HTTP front for the AU sale.
//   GET  /health                 -> {ok}
//   GET  /v1/sale                -> {open, offer, rules, stock, network}
//   POST /v1/orders  {auAddress} -> order (same open order again for the same AU address)
//   GET  /v1/orders/<id>         -> order
import http from "node:http";
import { pathToFileURL } from "node:url";
import { createHash, randomBytes } from "node:crypto";
import { AuSale, SaleError } from "./sale.js";
import { SaleStore } from "./store.js";
import { ElectrumClient } from "./electrum.js";
import { AuWalletRpc } from "./au-wallet-rpc.js";

/** Rolling-window request counter per IP bucket. Only salted hashes are kept in memory. */
// Per IP (IPv6 per /64), in memory, rolling window, salted hashes that change on every start.
export class IpLimiter {
  /** @param {object} opts limit (hits per window) and windowMs. */
  constructor({ limit, windowMs }) { this.limit = limit; this.windowMs = windowMs; this.salt = randomBytes(16); this.hits = new Map(); }
  /**
   * Counts one hit if the IP is under its limit.
   * @param {string} ip IP bucket (see ipBucket).
   * @param {number} [nowMs] Current time in milliseconds.
   * @returns {boolean} False when over the limit.
   */
  allow(ip, nowMs = Date.now()) {
    const k = createHash("sha256").update(this.salt).update(String(ip)).digest("hex");
    const list = (this.hits.get(k) || []).filter((t) => nowMs - t < this.windowMs);
    if (list.length >= this.limit) { this.hits.set(k, list); return false; }
    list.push(nowMs);
    this.hits.set(k, list);
    if (this.hits.size > 100000) this.hits.clear();
    return true;
  }
}

/**
 * The key a per-IP limit counts by. IPv4 counts per address; IPv6 per /64,
 * because one home or server usually gets a whole /64 and can rotate inside
 * it. Short IPv6 forms such as 2001:db8::1 are expanded first, so every
 * address of one /64 counts together. (Same as the AU relay's ipBucket.)
 * @param {string} ip Client IP address.
 * @returns {string} IPv4 address, or the IPv6 /64 prefix such as "2001:db8:0:1::/64".
 */
export function ipBucket(ip) {
  let a = String(ip || "?");
  if (a.startsWith("::ffff:") && a.includes(".")) return a.slice(7); // IPv4 in IPv6 form
  if (!a.includes(":")) return a;
  a = a.split("%")[0];
  const [head, tail = ""] = a.split("::");
  const h = head ? head.split(":") : [];
  const t = tail ? tail.split(":") : [];
  const groups = [...h, ...Array(Math.max(0, 8 - h.length - t.length)).fill("0"), ...t];
  return groups.slice(0, 4).map((g) => parseInt(g || "0", 16).toString(16)).join(":") + "::/64";
}

// When the sale sits behind a reverse proxy on the same machine (nginx on
// btc1), every request arrives from 127.0.0.1, so per-IP limits would count
// all customers as one: 5 new orders an hour for everyone together. With
// trustProxy, a request that comes from this machine's loopback address is
// counted by the X-Real-IP header the proxy sets. A request from anywhere
// else is always counted by its own address, and a missing or malformed
// header falls back to the socket address. (Same rule as the AU relay.)
const LOOPBACK = new Set(["127.0.0.1", "::1", "::ffff:127.0.0.1"]);
const IP_SHAPE = /^(?:\d{1,3}(?:\.\d{1,3}){3}|[0-9a-fA-F:]{2,39})$/;
/**
 * The client address a request is counted by (see the note above).
 * @param {http.IncomingMessage} req
 * @param {boolean} trustProxy Read X-Real-IP for requests from loopback.
 * @returns {string} IP address. Used only for in-memory limits; never logged.
 */
export function clientIp(req, trustProxy) {
  const sock = req.socket.remoteAddress;
  if (!trustProxy || !LOOPBACK.has(sock)) return sock;
  const h = req.headers["x-real-ip"];
  if (typeof h !== "string") return sock;
  const v = h.trim();
  return IP_SHAPE.test(v) ? v : sock;
}

/**
 * Builds the HTTP server for the sale routes listed at the top of this file.
 * Limits all requests per IP per minute and new orders per IP per hour.
 * Errors come back as {error: code}; unexpected errors as SERVICE_ERROR.
 * @param {AuSale} sale Sale logic.
 * @param {object} [opts] allowedOrigins, ordersPerHour (default 5),
 *   requestsPerMinute (default 60), trustProxy (default false; see
 *   clientIp) and demoPay (adds POST /demo/pay; demo only).
 * @returns {http.Server} Not yet listening.
 */
export function createSaleServer(sale, { allowedOrigins = [], ordersPerHour = 5, requestsPerMinute = 60, trustProxy = false, demoPay = null } = {}) {
  const orderLimiter = new IpLimiter({ limit: ordersPerHour, windowMs: 3600000 });
  const reqLimiter = new IpLimiter({ limit: requestsPerMinute, windowMs: 60000 });
  return http.createServer(async (req, res) => {
    const origin = req.headers.origin;
    const headers = { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" };
    if (origin && allowedOrigins.includes(origin)) {
      Object.assign(headers, { "Access-Control-Allow-Origin": origin, Vary: "Origin", "Access-Control-Allow-Headers": "Content-Type", "Access-Control-Allow-Methods": "GET, POST, OPTIONS" });
    }
    /** Sends obj as JSON with the given status. */
    const send = (status, obj) => { res.writeHead(status, headers); res.end(JSON.stringify(obj)); };
    try {
      if (req.method === "OPTIONS") { res.writeHead(204, headers); res.end(); return; }
      const ip = ipBucket(clientIp(req, trustProxy));
      if (!reqLimiter.allow(ip)) throw new SaleError("RATE_LIMITED", 429);
      const url = new URL(req.url, "http://sale.local");
      if (req.method === "GET" && url.pathname === "/health") return send(200, { ok: true });
      if (req.method === "GET" && url.pathname === "/v1/sale") return send(200, sale.status());
      const m = /^\/v1\/orders\/([A-Za-z0-9_]+)$/.exec(url.pathname);
      if (req.method === "GET" && m) return send(200, sale.getOrder(m[1]));
      if (req.method === "POST" && url.pathname === "/v1/orders") {
        if (!String(req.headers["content-type"] || "").startsWith("application/json")) return send(415, { error: "JSON_ONLY" });
        const body = await readJson(req);
        if (!orderLimiter.allow(ip)) throw new SaleError("RATE_LIMITED", 429);
        return send(200, sale.createOrder({ auAddress: body.auAddress }));
      }
      if (demoPay && req.method === "POST" && url.pathname === "/demo/pay") {
        const body = await readJson(req);
        return send(200, await demoPay(body));
      }
      return send(404, { error: "NOT_FOUND" });
    } catch (err) {
      const e = err instanceof SaleError ? err : new SaleError("SERVICE_ERROR", 500);
      if (e.status === 429 || e.status === 503) headers["Retry-After"] = "60";
      return send(e.status, { error: e.code });
    }
  });
}

/**
 * Reads a JSON object body of at most 4096 characters.
 * @param {http.IncomingMessage} req
 * @returns {Promise<object>}
 * @throws {SaleError} TOO_LARGE (413) or BAD_JSON.
 */
async function readJson(req) {
  let text = "";
  for await (const chunk of req) {
    text += chunk;
    if (text.length > 4096) throw new SaleError("TOO_LARGE", 413);
  }
  try {
    const v = JSON.parse(text);
    if (!v || typeof v !== "object" || Array.isArray(v)) throw new Error();
    return v;
  } catch {
    throw new SaleError("BAD_JSON");
  }
}

/**
 * Starts the sale from environment settings and runs tick() every 30 s.
 * @returns {Promise<void>}
 * @throws {Error} When the store, the extended key or the wallet settings are bad.
 */
// Settings come from the environment. Nothing is sold, and no AU is ever
// sent, unless AUTRADE_SALE_OPEN=true and AUTRADE_SALE_SEND=live are both set.
async function main() {
  const env = process.env;
  const store = new SaleStore(env.AUTRADE_SALE_DB || "./autrade-sale.db");
  const btc = new ElectrumClient({ host: env.AUTRADE_SALE_ELECTRUM_HOST || "127.0.0.1", port: env.AUTRADE_SALE_ELECTRUM_PORT || 50002, useTls: env.AUTRADE_SALE_ELECTRUM_TLS !== "false" });
  const sendMode = env.AUTRADE_SALE_SEND || "off";
  const auWallet = sendMode === "live" ? new AuWalletRpc({
    host: env.AUTRADE_SALE_AU_HOST || "127.0.0.1",
    port: env.AUTRADE_SALE_AU_PORT || 11081,
    user: env.AUTRADE_SALE_AU_USER,
    pass: env.AUTRADE_SALE_AU_PASS,
    wallet: env.AUTRADE_SALE_AU_WALLET || "sale"
  }) : null;
  const sale = new AuSale({
    store, btc, auWallet,
    xpub: env.AUTRADE_SALE_XPUB,
    options: {
      saleOpen: env.AUTRADE_SALE_OPEN === "true",
      sendMode,
      btcNetwork: env.AUTRADE_SALE_BTC_NETWORK || "main",
      ...(env.AUTRADE_SALE_MAX_PER_DAY ? { maxDeliveriesPerDay: Number(env.AUTRADE_SALE_MAX_PER_DAY) } : {})
    },
    log: (m) => console.log(new Date().toISOString(), m)
  });
  await sale.syncBtc(); // orders wait until the BTC height is known
  const server = createSaleServer(sale, {
    allowedOrigins: (env.AUTRADE_SALE_ORIGINS || "").split(",").filter(Boolean),
    // Set AUTRADE_SALE_TRUST_PROXY=1 when nginx on the same machine forwards
    // to the sale, so each customer is counted by their own address.
    trustProxy: env.AUTRADE_SALE_TRUST_PROXY === "1"
  });
  const port = Number(env.AUTRADE_SALE_PORT || 8788);
  server.listen(port, env.AUTRADE_SALE_BIND || "127.0.0.1", () => console.log(`AU sale on ${port}: open=${sale.opt.saleOpen} send=${sendMode} network=${sale.opt.btcNetwork}`));
  // One sale round; errors are logged and the next round still runs.
  const loop = async () => { try { await sale.tick(); } catch (e) { console.log("tick:", e.message); } };
  setInterval(loop, 30000);
  loop();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main().catch((e) => { console.error(e.message); process.exit(1); });
