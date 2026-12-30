#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// HTTP front end for the AU balance relay.
//
//   POST /v1/challenge  {address, takerKey}                 -> {challengeId, message, expiresAt}
//   POST /v1/attest     {challengeId, signature, outpoints?, previousLinkToken?, restoreId?, restoreBox?} -> {attestation, waitForConfirmations?, linked}
//   POST /v1/renew      {address, takerKey, linkToken?, outpoints?, restoreId?, restoreBox?} -> {attestation, waitForConfirmations?, linked, restoreSaved?}
//   POST /v1/restore    {takerKey, restoreId}                  -> {links: [{box, linkToken}]}
//   POST /v1/unlink     {address, takerKey}                    -> {unlinked}
//   POST /v1/balance    {address, outpoints?}              -> {confirmed_au, waiting_au, meets_minimum, check}
//   GET  /v1/keys       relay-keys.json format
//   GET  /health
//
// Settings: see README.md. AUTRADE_RELAY_DB is the SQLite file for the daily
// per-address limit (default ./autrade-relay.db, mode 600, keyed hashes only).
// AUTRADE_RELAY_HASH_KEY_FILE is the secret key for those hashes (default
// the database path plus ".hashkey", made on first start, mode 600).
//
// The relay holds no funds and no user keys. It keeps no logs of addresses.
import http from "node:http";
import { readFileSync, statSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { AuRpcClient } from "./au-rpc-client.js";
import { AuRelay, RelayError, errorKind } from "./relay.js";
import { SlidingWindowLimiter } from "./limits.js";
import { openSqliteVouchStore } from "./vouch-store.js";

const MAX_BODY = 8 * 1024;

/**
 * Reads a request body as UTF-8, up to MAX_BODY (8 KiB).
 * @param {http.IncomingMessage} req
 * @returns {Promise<string>} The body text.
 * @throws {RelayError} BODY_TOO_LARGE (413) when the body is larger than the
 *   limit; the connection is cut when it is far larger.
 */
function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    let tooLarge = false;
    const chunks = [];
    req.on("data", (c) => {
      size += c.length;
      if (size > MAX_BODY * 16) { req.destroy(); return; }
      if (size > MAX_BODY) { tooLarge = true; return; }
      chunks.push(c);
    });
    req.on("end", () => (tooLarge ? reject(new RelayError("BODY_TOO_LARGE", 413)) : resolve(Buffer.concat(chunks).toString("utf8"))));
    req.on("error", reject);
  });
}

/**
 * The key a per-IP limit counts by. IPv4 counts per address; IPv6 per /64,
 * because one home or server usually gets a whole /64 and can rotate inside
 * it. This only limits load: no discount or attestation is ever tied to an IP.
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

// healthInfo, if given, adds fields to GET /health (the local test start
// uses it to report whether the AU node answers).
// Limits per IP (IPv6 per /64), in memory with a one-minute rolling window:
//   perMinute       all POST requests (default 30)
//   checksPerMinute requests that may reach the AU node: attest, renew, balance (default 10)
//   challengesPerMinute new challenges (default 10)
// The relay adds a limit per AU address and a cap on node checks for all
// callers together, so changing IP addresses does not get around them.
// When the relay sits behind a reverse proxy on the same machine (nginx on
// btc1), every request arrives from 127.0.0.1, so the per-IP limits would
// count all callers as one. With trustProxy, a request that comes from this
// machine's loopback address is counted by the X-Real-IP header the proxy
// sets. A request from anywhere else is always counted by its own address,
// and a missing or malformed header falls back to the socket address.
const LOOPBACK = new Set(["127.0.0.1", "::1", "::ffff:127.0.0.1"]);
const IP_SHAPE = /^(?:\d{1,3}(?:\.\d{1,3}){3}|[0-9a-fA-F:]{2,39})$/;
/**
 * The client address a request is counted by (see the note above).
 * @param {http.IncomingMessage} req
 * @param {boolean} trustProxy Read X-Real-IP for requests from loopback.
 * @returns {string} IP address. Used only for in-memory rate limits; never logged.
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
 * Builds the HTTP server for the relay routes listed at the top of this file.
 * Adds CORS headers only for allowedOrigins and limits POST requests per IP.
 * Every error answer names a code, its kind, whether to retry, and
 * fallback "standard_fee"; it never carries an attestation.
 * @param {AuRelay} relay Relay logic.
 * @param {object} [opts] allowedOrigins, perMinute (default 30),
 *   checksPerMinute (default 10), balancePerMinute (default 4, /v1/balance only),
 *   challengesPerMinute (default 10, /v1/challenge only), healthInfo (function adding /health
 *   fields) and trustProxy (default false).
 * @returns {http.Server} Not yet listening.
 */
export function createRelayServer(relay, { allowedOrigins = [], perMinute = 30, checksPerMinute = 10, balancePerMinute = 4, challengesPerMinute = 10, healthInfo = null, trustProxy = false } = {}) {
  const limiter = new SlidingWindowLimiter({ limit: perMinute, windowMs: 60000 });
  const checkLimiter = new SlidingWindowLimiter({ limit: checksPerMinute, windowMs: 60000 });
  // The read-only balance needs no signature, so it gets a tighter limit of
  // its own: it cannot keep the node busy for people who are linking.
  const balanceLimiter = new SlidingWindowLimiter({ limit: balancePerMinute, windowMs: 60000 });
  // Challenges are not limited per AU address (see relay.js), so they have
  // a per-IP limit of their own.
  const challengeLimiter = new SlidingWindowLimiter({ limit: challengesPerMinute, windowMs: 60000 });
  return http.createServer(async (req, res) => {
    const origin = req.headers.origin;
    const headers = { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" };
    if (origin && allowedOrigins.includes(origin)) {
      headers["Access-Control-Allow-Origin"] = origin;
      headers["Vary"] = "Origin";
      headers["Access-Control-Allow-Headers"] = "Content-Type";
      headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS";
    }
    /** Sends obj as JSON with the given status. */
    const send = (status, obj) => { res.writeHead(status, headers); res.end(JSON.stringify(obj)); };
    try {
      if (req.method === "OPTIONS") { res.writeHead(204, headers); res.end(); return; }
      const url = new URL(req.url, "http://relay.local");
      if (req.method === "GET" && url.pathname === "/health") return send(200, { ok: true, ...(healthInfo ? healthInfo() : {}) });
      if (req.method === "GET" && url.pathname === "/v1/keys") return send(200, relay.keysDocument());
      if (req.method !== "POST" || !["/v1/challenge", "/v1/attest", "/v1/renew", "/v1/unlink", "/v1/restore", "/v1/balance"].includes(url.pathname)) return send(404, { error: "NOT_FOUND" });
      const ip = ipBucket(clientIp(req, trustProxy));
      if (!limiter.allow(`ip:${ip}`, Date.now())) throw new RelayError("RATE_LIMITED", 429);
      if ((url.pathname === "/v1/attest" || url.pathname === "/v1/renew" || url.pathname === "/v1/balance") && !checkLimiter.allow(`ip:${ip}`, Date.now())) throw new RelayError("RATE_LIMITED", 429);
      if (url.pathname === "/v1/balance" && !balanceLimiter.allow(`ip:${ip}`, Date.now())) throw new RelayError("RATE_LIMITED", 429);
      if (url.pathname === "/v1/challenge" && !challengeLimiter.allow(`ip:${ip}`, Date.now())) throw new RelayError("RATE_LIMITED", 429);
      if (!String(req.headers["content-type"] || "").startsWith("application/json")) return send(415, { error: "JSON_ONLY" });
      let body;
      try { body = JSON.parse(await readBody(req)); } catch (e) { if (e instanceof RelayError) throw e; return send(400, { error: "BAD_JSON" }); }
      if (!body || typeof body !== "object" || Array.isArray(body)) return send(400, { error: "BAD_JSON" });
      if (url.pathname === "/v1/challenge") return send(200, relay.createChallenge({ address: body.address, takerKey: body.takerKey }));
      if (url.pathname === "/v1/restore") return send(200, relay.restore({ takerKey: body.takerKey, restoreId: body.restoreId }));
      if (url.pathname === "/v1/unlink") return send(200, relay.unlink({ address: body.address, takerKey: body.takerKey, linkToken: body.linkToken ?? null }));
      if (url.pathname === "/v1/balance") return send(200, await relay.balance({ address: body.address, outpoints: body.outpoints ?? null }));
      const out = url.pathname === "/v1/renew"
        ? await relay.renew({ address: body.address, takerKey: body.takerKey, linkToken: body.linkToken ?? null, outpoints: body.outpoints ?? null, restoreId: body.restoreId ?? null, restoreBox: body.restoreBox ?? null })
        : await relay.attest({ challengeId: body.challengeId, signature: body.signature, outpoints: body.outpoints ?? null, previousLinkToken: body.previousLinkToken ?? null, restoreId: body.restoreId ?? null, restoreBox: body.restoreBox ?? null });
      return send(200, {
        attestation: out.attestation,
        // eligible | not_eligible | waiting_for_confirmations. Only "eligible"
        // with a valid attestation means the 0.05% applies.
        result: out.result,
        check: out.check,
        linked: Boolean(out.linked),
        ...(out.linkToken ? { linkToken: out.linkToken } : {}),
        ...(out.restoreSaved ? { restoreSaved: true } : {}),
        ...(out.waitForConfirmations ? { waitForConfirmations: true } : {})
      });
    } catch (err) {
      const e = err instanceof RelayError ? err : new RelayError("NODE_UNAVAILABLE", 503);
      if (e.status === 413) headers.Connection = "close";
      const kind = errorKind(e.code);
      const retryable = kind === "service_unavailable" || kind === "rate_limited" || kind === "needs_outpoints";
      if (kind === "service_unavailable" || kind === "rate_limited") headers["Retry-After"] = "30";
      // An error never carries an attestation or "eligible": the taker pays
      // the standard 0.10%, and the swap goes on.
      return send(kind === "service_unavailable" && e.status < 500 ? 503 : e.status, { error: e.code, kind, retryable, fallback: "standard_fee" });
    }
  });
}

/**
 * Loads the relay signing key from a JSON file.
 * @param {string} path Key file with kid, secret_key_hex and optional valid_from.
 * @returns {{kid: string, secretKeyHex: string, validFrom: number}}
 * @throws {Error} When the file can be read by group or others (needs chmod
 *   600), or lacks kid or a 64-hex secret. The secret is never printed.
 */
export function loadKeyFile(path) {
  const st = statSync(path);
  if ((st.mode & 0o077) !== 0) throw new Error(`Key file ${path} must not be readable by group or others (chmod 600).`);
  const k = JSON.parse(readFileSync(path, "utf8"));
  if (!k.kid || !/^[0-9a-f]{64}$/.test(k.secret_key_hex || "")) throw new Error("Key file must hold kid and secret_key_hex.");
  return { kid: k.kid, secretKeyHex: k.secret_key_hex, validFrom: k.valid_from ?? 0 };
}

/**
 * Starts the relay from environment settings (see README.md): key file, AU
 * node RPC, SQLite path, allowed origins, rate and proxy settings.
 * @returns {Promise<void>}
 * @throws {Error} When AUTRADE_RELAY_KEY_FILE is not set or the key or
 *   database cannot be opened.
 */
async function main() {
  const env = process.env;
  const keyPath = env.AUTRADE_RELAY_KEY_FILE;
  if (!keyPath) throw new Error("Set AUTRADE_RELAY_KEY_FILE (see scripts/keygen.js).");
  const rpc = new AuRpcClient({
    host: env.AU_RPC_HOST || "127.0.0.1",
    port: Number(env.AU_RPC_PORT || 0),
    user: env.AU_RPC_USER || "",
    pass: env.AU_RPC_PASS || "",
    timeoutMs: 15000
  });
  // The daily per-address limit is kept in SQLite so it survives restarts.
  // The hash key lives in its own file (AUTRADE_RELAY_HASH_KEY_FILE, or the
  // database path plus ".hashkey"), made with mode 600 on first start.
  const vouchStore = await openSqliteVouchStore({
    path: env.AUTRADE_RELAY_DB || "autrade-relay.db",
    hashKeyPath: env.AUTRADE_RELAY_HASH_KEY_FILE || undefined
  });
  const legacy = vouchStore.legacyCounts();
  if (legacy.vouches || legacy.links) console.log(`Vouch store: ${legacy.links} links and ${legacy.vouches} vouches still use the old unkeyed hash; each moves to the keyed hash when it is next used.`);
  const relay = new AuRelay({ rpc, key: loadKeyFile(keyPath), vouchStore });
  const server = createRelayServer(relay, {
    allowedOrigins: (env.AUTRADE_RELAY_ORIGINS || "https://autrade.io,http://localhost:8080").split(",").map((s) => s.trim()).filter(Boolean),
    perMinute: Number(env.AUTRADE_RELAY_RATE_PER_MIN || 30),
    trustProxy: env.AUTRADE_RELAY_TRUST_PROXY === "1"
  });
  const host = env.AUTRADE_RELAY_HOST || "127.0.0.1";
  const port = Number(env.AUTRADE_RELAY_PORT || 8787);
  server.listen(port, host, () => console.log(`AuTrade relay listening on http://${host}:${port} (kid ${relay.key.kid})`));
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => { console.error(e.message); process.exit(1); });
}
