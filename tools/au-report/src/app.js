// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The HTTP handler, without the listening socket (see server.js).
import { randomUUID } from "node:crypto";
import { parseReport, buildMessage, ReportError } from "./report.js";
import { WindowLimit, clientKey } from "./limits.js";

export const MAX_BODY_BYTES = 3 * 1024 * 1024;

/**
 * Builds the request handler for the bug report service.
 * Routes: GET /v1/health, POST /v1/report (JSON from the app). Checks the
 * origin, rate limits per client (hourly and daily) and overall (daily),
 * runs at most 4 sends at once, checks the report and passes the email to send.
 * @param {object} opts send (async function(message, id)), to, from,
 *   allowedOrigins, trustProxy (read X-Forwarded-For), perClientPerHour
 *   (default 5), perClientPerDay (default 20), globalPerDay (default 300) and now.
 * @returns {function(http.IncomingMessage, http.ServerResponse): Promise<void>}
 * Security: the client address is used only for in-memory limits; logs hold
 * no report text and no address.
 */
export function createHandler({
  send,
  to = "dev@autrade.io",
  from = "AuTrade reports <reports@autrade.io>",
  allowedOrigins = ["https://autrade.io"],
  trustProxy = false,
  perClientPerHour = 5,
  perClientPerDay = 20,
  globalPerDay = 300,
  now = () => Date.now()
}) {
  const hourly = new WindowLimit({ max: perClientPerHour, windowMs: 3600_000, now });
  const daily = new WindowLimit({ max: perClientPerDay, windowMs: 86400_000, now });
  const global = new WindowLimit({ max: globalPerDay, windowMs: 86400_000, now });
  let inFlight = 0;

  /** Adds CORS headers when the request comes from an allowed origin. */
  function cors(req, res) {
    const origin = req.headers.origin;
    if (origin && allowedOrigins.includes(origin)) {
      res.setHeader("Access-Control-Allow-Origin", origin);
      res.setHeader("Vary", "Origin");
      res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
      res.setHeader("Access-Control-Allow-Headers", "Content-Type");
      res.setHeader("Access-Control-Max-Age", "600");
    }
  }

  /** Sends a JSON answer that must not be cached. */
  function reply(res, status, body) {
    res.writeHead(status, { "Content-Type": "application/json", "Cache-Control": "no-store" });
    res.end(JSON.stringify(body));
  }

  /** Rate-limit key for a request (IPv4 or IPv6 /64). */
  function clientOf(req) {
    // Behind a reverse proxy on the same machine, the proxy passes the
    // client's address; it is used only for the rate limit, never logged.
    const fwd = trustProxy ? String(req.headers["x-forwarded-for"] ?? "").split(",")[0].trim() : "";
    return clientKey(fwd || req.socket?.remoteAddress);
  }

  return async function handler(req, res) {
    cors(req, res);
    const url = new URL(req.url, "http://localhost");
    if (req.method === "OPTIONS") { res.writeHead(204); return res.end(); }
    if (req.method === "GET" && url.pathname === "/v1/health") return reply(res, 200, { ok: true });
    if (url.pathname !== "/v1/report") return reply(res, 404, { error: "not_found" });
    if (req.method !== "POST") return reply(res, 405, { error: "method_not_allowed" });
    if (req.headers.origin && !allowedOrigins.includes(req.headers.origin)) return reply(res, 403, { error: "origin_not_allowed" });
    if (!String(req.headers["content-type"] ?? "").startsWith("application/json")) return reply(res, 415, { error: "json_only" });

    const key = clientOf(req);
    if (!hourly.take(key) || !daily.take(key)) return reply(res, 429, { error: "rate_limited", message: "Too many reports from this address. Try again later." });
    if (!global.take("all")) return reply(res, 503, { error: "busy", message: "The report service is busy. Try again tomorrow." });
    if (inFlight >= 4) return reply(res, 503, { error: "busy", message: "The report service is busy. Try again in a minute." });

    inFlight += 1;
    try {
      const chunks = [];
      let size = 0;
      for await (const c of req) {
        size += c.length;
        if (size > MAX_BODY_BYTES) return reply(res, 413, { error: "too_large" });
        chunks.push(c);
      }
      let body;
      try {
        body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
      } catch {
        return reply(res, 400, { error: "bad_json" });
      }
      const report = parseReport(body);
      const id = randomUUID();
      await send(buildMessage(report, { to, from, id, now: new Date(now()) }), id);
      return reply(res, 200, { ok: true, id });
    } catch (e) {
      if (e instanceof ReportError) return reply(res, 400, { error: e.code, message: e.message });
      // No report content and no client address in the log.
      console.error(`report: send failed (${e?.code ?? e?.name ?? "error"})`);
      return reply(res, 502, { error: "send_failed", message: "The report could not be sent. Try again later." });
    } finally {
      inFlight -= 1;
    }
  };
}
