#!/usr/bin/env node
// HTTP front end for the AU balance relay.
//
//   POST /v1/challenge  {address, takerKey}                 -> {challengeId, message, expiresAt}
//   POST /v1/attest     {challengeId, signature, outpoints?} -> {attestation, waitForConfirmations?, linked}
//   POST /v1/renew      {address, takerKey, outpoints?}        -> {attestation, waitForConfirmations?, linked}
//   POST /v1/unlink     {address, takerKey}                    -> {unlinked}
//   GET  /v1/keys       relay-keys.json format
//   GET  /health
//
// Settings: see README.md. AUTRADE_RELAY_DB is the SQLite file for the daily
// per-address limit (default ./autrade-relay.db, mode 600, hashes only).
//
// The relay holds no funds and no user keys. It keeps no logs of addresses.
import http from "node:http";
import { readFileSync, statSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { AuRpcClient } from "./au-rpc-client.js";
import { AuRelay, RelayError } from "./relay.js";
import { openSqliteVouchStore } from "./vouch-store.js";

const MAX_BODY = 8 * 1024;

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

class RateLimiter {
  constructor({ perMinute }) { this.perMinute = perMinute; this.hits = new Map(); }
  allow(ip, nowMs) {
    const windowStart = nowMs - 60000;
    const list = (this.hits.get(ip) || []).filter((t) => t > windowStart);
    if (list.length >= this.perMinute) { this.hits.set(ip, list); return false; }
    list.push(nowMs);
    this.hits.set(ip, list);
    if (this.hits.size > 50000) this.hits.clear();
    return true;
  }
}

// healthInfo, if given, adds fields to GET /health (the local test start
// uses it to report whether the AU node answers).
export function createRelayServer(relay, { allowedOrigins = [], perMinute = 30, healthInfo = null } = {}) {
  const limiter = new RateLimiter({ perMinute });
  return http.createServer(async (req, res) => {
    const origin = req.headers.origin;
    const headers = { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" };
    if (origin && allowedOrigins.includes(origin)) {
      headers["Access-Control-Allow-Origin"] = origin;
      headers["Vary"] = "Origin";
      headers["Access-Control-Allow-Headers"] = "Content-Type";
      headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS";
    }
    const send = (status, obj) => { res.writeHead(status, headers); res.end(JSON.stringify(obj)); };
    try {
      if (req.method === "OPTIONS") { res.writeHead(204, headers); res.end(); return; }
      const url = new URL(req.url, "http://relay.local");
      if (req.method === "GET" && url.pathname === "/health") return send(200, { ok: true, ...(healthInfo ? healthInfo() : {}) });
      if (req.method === "GET" && url.pathname === "/v1/keys") return send(200, relay.keysDocument());
      if (req.method !== "POST" || !["/v1/challenge", "/v1/attest", "/v1/renew", "/v1/unlink"].includes(url.pathname)) return send(404, { error: "NOT_FOUND" });
      if (!limiter.allow(req.socket.remoteAddress || "?", Date.now())) return send(429, { error: "RATE_LIMITED" });
      if (!String(req.headers["content-type"] || "").startsWith("application/json")) return send(415, { error: "JSON_ONLY" });
      let body;
      try { body = JSON.parse(await readBody(req)); } catch (e) { if (e instanceof RelayError) throw e; return send(400, { error: "BAD_JSON" }); }
      if (!body || typeof body !== "object" || Array.isArray(body)) return send(400, { error: "BAD_JSON" });
      if (url.pathname === "/v1/challenge") return send(200, relay.createChallenge({ address: body.address, takerKey: body.takerKey }));
      if (url.pathname === "/v1/unlink") return send(200, relay.unlink({ address: body.address, takerKey: body.takerKey }));
      const out = url.pathname === "/v1/renew"
        ? await relay.renew({ address: body.address, takerKey: body.takerKey, outpoints: body.outpoints ?? null })
        : await relay.attest({ challengeId: body.challengeId, signature: body.signature, outpoints: body.outpoints ?? null });
      return send(200, { attestation: out.attestation, linked: Boolean(out.linked), ...(out.waitForConfirmations ? { waitForConfirmations: true } : {}) });
    } catch (err) {
      if (err instanceof RelayError) {
        if (err.status === 413) headers.Connection = "close";
        return send(err.status, { error: err.code });
      }
      return send(502, { error: "NODE_UNAVAILABLE" });
    }
  });
}

export function loadKeyFile(path) {
  const st = statSync(path);
  if ((st.mode & 0o077) !== 0) throw new Error(`Key file ${path} must not be readable by group or others (chmod 600).`);
  const k = JSON.parse(readFileSync(path, "utf8"));
  if (!k.kid || !/^[0-9a-f]{64}$/.test(k.secret_key_hex || "")) throw new Error("Key file must hold kid and secret_key_hex.");
  return { kid: k.kid, secretKeyHex: k.secret_key_hex, validFrom: k.valid_from ?? 0 };
}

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
  const vouchStore = await openSqliteVouchStore({ path: env.AUTRADE_RELAY_DB || "autrade-relay.db" });
  const relay = new AuRelay({ rpc, key: loadKeyFile(keyPath), vouchStore });
  const server = createRelayServer(relay, {
    allowedOrigins: (env.AUTRADE_RELAY_ORIGINS || "https://autrade.io,http://localhost:8080").split(",").map((s) => s.trim()).filter(Boolean),
    perMinute: Number(env.AUTRADE_RELAY_RATE_PER_MIN || 30)
  });
  const host = env.AUTRADE_RELAY_HOST || "127.0.0.1";
  const port = Number(env.AUTRADE_RELAY_PORT || 8787);
  server.listen(port, host, () => console.log(`AuTrade relay listening on http://${host}:${port} (kid ${relay.key.kid})`));
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => { console.error(e.message); process.exit(1); });
}
