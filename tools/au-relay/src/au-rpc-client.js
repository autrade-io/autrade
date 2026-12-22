// AU node JSON-RPC client. Ported from the earlier AuTrade integration_v1/au-rpc-client.js.
// Keeps exact decimal values (valueExact) so AU amounts never pass through floats.
import http from "node:http";
import https from "node:https";

const BASE_UNITS_PER_AU = 100000000n;
const DEFAULT_MAX_RESPONSE_BYTES = 2 * 1024 * 1024;
const EXACT_DECIMAL_SYMBOL = Symbol("autradeExactDecimal");

function createExactDecimalToken(rawToken) {
  return { [EXACT_DECIMAL_SYMBOL]: rawToken };
}

function isExactDecimalToken(val) {
  return Boolean(val && typeof val === "object" && Object.prototype.hasOwnProperty.call(val, EXACT_DECIMAL_SYMBOL));
}

function parseJsonPreservingDecimals(rawText) {
  let pos = 0;
  const len = rawText.length;

  function skipWs() {
    while (pos < len) {
      const c = rawText.charCodeAt(pos);
      if (c === 32 || c === 9 || c === 10 || c === 13) pos += 1;
      else break;
    }
  }

  function parseValue() {
    skipWs();
    if (pos >= len) throw new Error("Unexpected end of JSON input.");
    const ch = rawText[pos];
    if (ch === "{") return parseObject();
    if (ch === "[") return parseArray();
    if (ch === '"') return parseString();
    if (ch === "t" && rawText.slice(pos, pos + 4) === "true") { pos += 4; return true; }
    if (ch === "f" && rawText.slice(pos, pos + 5) === "false") { pos += 5; return false; }
    if (ch === "n" && rawText.slice(pos, pos + 4) === "null") { pos += 4; return null; }
    if (ch === "-" || (ch >= "0" && ch <= "9")) return parseNumberToken();
    throw new Error(`Unexpected character '${ch}' at position ${pos}.`);
  }

  function parseString() {
    pos += 1;
    let out = "";
    while (pos < len) {
      const ch = rawText[pos];
      if (ch === '"') { pos += 1; return out; }
      const code = rawText.charCodeAt(pos);
      if (code >= 0 && code <= 0x1f) throw new Error(`Disallowed control char 0x${code.toString(16)}.`);
      if (ch === "\\") {
        pos += 1;
        if (pos >= len) throw new Error("Unterminated escape.");
        const esc = rawText[pos];
        if (esc === '"') out += '"';
        else if (esc === "\\") out += "\\";
        else if (esc === "/") out += "/";
        else if (esc === "b") out += "\b";
        else if (esc === "f") out += "\f";
        else if (esc === "n") out += "\n";
        else if (esc === "r") out += "\r";
        else if (esc === "t") out += "\t";
        else if (esc === "u") {
          const hex = rawText.slice(pos + 1, pos + 5);
          if (!/^[0-9a-fA-F]{4}$/.test(hex)) throw new Error("Invalid unicode escape.");
          out += String.fromCharCode(parseInt(hex, 16));
          pos += 4;
        } else throw new Error(`Invalid escape '\\${esc}'.`);
        pos += 1;
      } else { out += ch; pos += 1; }
    }
    throw new Error("Unterminated JSON string.");
  }

  function parseNumberToken() {
    const start = pos;
    if (rawText[pos] === "-") pos += 1;
    if (pos >= len || rawText[pos] < "0" || rawText[pos] > "9") throw new Error("Invalid JSON number.");
    if (rawText[pos] === "0") pos += 1;
    else while (pos < len && rawText[pos] >= "0" && rawText[pos] <= "9") pos += 1;
    if (pos < len && rawText[pos] === ".") {
      pos += 1;
      if (pos >= len || rawText[pos] < "0" || rawText[pos] > "9") throw new Error("Invalid fraction.");
      while (pos < len && rawText[pos] >= "0" && rawText[pos] <= "9") pos += 1;
    }
    if (pos < len && (rawText[pos] === "e" || rawText[pos] === "E")) {
      pos += 1;
      if (pos < len && (rawText[pos] === "+" || rawText[pos] === "-")) pos += 1;
      if (pos >= len || rawText[pos] < "0" || rawText[pos] > "9") throw new Error("Invalid exponent.");
      while (pos < len && rawText[pos] >= "0" && rawText[pos] <= "9") pos += 1;
    }
    return createExactDecimalToken(rawText.slice(start, pos));
  }

  function parseArray() {
    pos += 1;
    const arr = [];
    skipWs();
    if (pos < len && rawText[pos] === "]") { pos += 1; return arr; }
    while (pos < len) {
      arr.push(parseValue());
      skipWs();
      if (rawText[pos] === ",") { pos += 1; continue; }
      if (rawText[pos] === "]") { pos += 1; return arr; }
      throw new Error("Invalid array delimiter.");
    }
    throw new Error("Unterminated array.");
  }

  function parseObject() {
    pos += 1;
    const obj = Object.create(null);
    const seenKeys = new Set();
    skipWs();
    if (pos < len && rawText[pos] === "}") { pos += 1; return obj; }
    while (pos < len) {
      skipWs();
      if (pos >= len || rawText[pos] !== '"') throw new Error("Expected string key.");
      const key = parseString();
      if (seenKeys.has(key)) throw new Error(`Duplicate JSON key '${key}'.`);
      seenKeys.add(key);
      skipWs();
      if (rawText[pos] !== ":") throw new Error(`Expected ':' after '${key}'.`);
      pos += 1;
      obj[key] = parseValue();
      skipWs();
      if (rawText[pos] === ",") { pos += 1; continue; }
      if (rawText[pos] === "}") { pos += 1; return obj; }
      throw new Error("Invalid object delimiter.");
    }
    throw new Error("Unterminated object.");
  }

  const root = parseValue();
  skipWs();
  if (pos !== len) throw new Error("Trailing tokens in JSON.");
  return root;
}

function materializeRpcNode(node, currentKey = null) {
  if (isExactDecimalToken(node)) {
    const rawToken = node[EXACT_DECIMAL_SYMBOL];
    const intKeys = new Set(["blocks", "height", "vout", "confirmations", "version", "time", "mediantime", "code"]);
    if (currentKey && intKeys.has(currentKey) && /^-?\d+$/.test(rawToken)) {
      const num = Number(rawToken);
      if (!Number.isSafeInteger(num)) throw new Error(`Unsafe int for '${currentKey}': ${rawToken}`);
      return num;
    }
    return rawToken;
  }
  if (Array.isArray(node)) return node.map((item) => materializeRpcNode(item, currentKey));
  if (node && typeof node === "object") {
    const out = {};
    for (const k of Object.keys(node)) out[k] = materializeRpcNode(node[k], k);
    if (typeof out.value === "string" && out.valueExact === undefined) out.valueExact = out.value;
    return out;
  }
  return node;
}

function decimalAuToBaseUnits(value) {
  if (typeof value === "bigint") {
    if (value < 0n) throw new Error("Negative AU base units are not allowed.");
    return value;
  }
  if (typeof value !== "string") throw new Error("AU value must be exact decimal string or BigInt.");
  const str = value.trim();
  if (!/^\d+(\.\d+)?$/.test(str)) throw new Error(`Invalid AU decimal string: ${str}`);
  const [wholePart, fracRaw = ""] = str.split(".");
  if (fracRaw.length > 8) throw new Error(`AU precision exceeds 8 decimals: ${str}`);
  return BigInt(wholePart) * BASE_UNITS_PER_AU + BigInt(fracRaw.padEnd(8, "0"));
}

function isLoopbackHost(host) {
  const h = String(host || "").trim().toLowerCase();
  return h === "127.0.0.1" || h === "localhost" || h === "::1";
}

function validateRpcConfig({ host, port, user, pass, useTls = false, allowInsecureHttp = false, timeoutMs, maxResponseBytes }) {
  if (!host || typeof host !== "string" || !host.trim()) throw new Error("Invalid RPC host.");
  const cleanHost = host.trim();
  if (!useTls && !isLoopbackHost(cleanHost) && !allowInsecureHttp) {
    throw new Error(`Non-loopback RPC host '${cleanHost}' requires TLS or allowInsecureHttp=true.`);
  }
  const hasUser = Boolean(user && String(user).length > 0);
  const hasPass = Boolean(pass && String(pass).length > 0);
  if (hasUser !== hasPass) throw new Error("RPC credentials require both user and pass, or neither.");
  if (!Number.isSafeInteger(Number(port)) || Number(port) <= 0 || Number(port) > 65535) throw new Error("Invalid RPC port.");
  if (!Number.isSafeInteger(Number(timeoutMs)) || Number(timeoutMs) <= 0 || Number(timeoutMs) > 120000) throw new Error("Invalid timeoutMs.");
  if (!Number.isSafeInteger(Number(maxResponseBytes)) || Number(maxResponseBytes) <= 0 || Number(maxResponseBytes) > 67108864) throw new Error("Invalid maxResponseBytes.");
}

function httpJsonRpc(cfg, method, params) {
  validateRpcConfig(cfg);
  return new Promise((resolve, reject) => {
    const requestId = `autrade-rpc-${Date.now()}-${Math.random().toString(16).slice(2, 10)}`;
    const body = JSON.stringify({ jsonrpc: "1.0", id: requestId, method, params });
    const headers = { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body) };
    if (cfg.user && cfg.pass) {
      headers.Authorization = `Basic ${Buffer.from(`${cfg.user}:${cfg.pass}`, "utf8").toString("base64")}`;
    }
    const transport = cfg.useTls ? https : http;
    const req = transport.request(
      { hostname: cfg.host.trim(), port: Number(cfg.port), path: "/", method: "POST", headers, timeout: Number(cfg.timeoutMs) },
      (res) => {
        const chunks = [];
        let totalBytes = 0;
        let abortedForSize = false;
        res.on("data", (chunk) => {
          if (abortedForSize) return;
          totalBytes += chunk.length;
          if (totalBytes > Number(cfg.maxResponseBytes)) {
            abortedForSize = true;
            req.destroy(new Error(`RPC response exceeded maxResponseBytes (${cfg.maxResponseBytes}).`));
            return;
          }
          chunks.push(chunk);
        });
        res.on("end", () => {
          if (abortedForSize) return;
          const raw = Buffer.concat(chunks).toString("utf8");
          let parsed = null;
          let parseErr = null;
          try { parsed = materializeRpcNode(parseJsonPreservingDecimals(raw), null); } catch (err) { parseErr = err; }
          if (parsed && parsed.error) return reject(new Error(`RPC error for ${method}: ${parsed.error.message || JSON.stringify(parsed.error)}`));
          if (res.statusCode === 401) return reject(new Error("RPC authentication failed (HTTP 401)."));
          if (res.statusCode < 200 || res.statusCode >= 300) return reject(new Error(`RPC HTTP status error (${res.statusCode}) on ${method}.`));
          if (parseErr || !parsed) return reject(new Error(`Invalid JSON on ${method}: ${parseErr ? parseErr.message : "empty"}`));
          if (parsed.id !== requestId) return reject(new Error(`RPC id mismatch: expected '${requestId}', got '${String(parsed.id)}'.`));
          return resolve(parsed.result);
        });
      }
    );
    req.on("timeout", () => { req.destroy(); reject(new Error(`RPC timeout on ${method}`)); });
    req.on("error", (err) => reject(new Error(`RPC transport error on ${method}: ${err.message}`)));
    req.write(body);
    req.end();
  });
}

// Read-only node calls the relay and its local check scripts use.
export const READ_ONLY_METHODS = new Set([
  "getblockchaininfo", "getinfo", "getbestblockhash", "getblockhash", "getblockheader",
  "gettxout", "scantxoutset", "verifymessage", "listunspent", "help"
]);

class AuRpcClient {
  constructor({
    nodeId,
    operator = null,
    provider = null,
    host = "127.0.0.1",
    port = 21080,
    user = "",
    pass = "",
    useTls = false,
    allowInsecureHttp = false,
    timeoutMs = 5000,
    maxResponseBytes = DEFAULT_MAX_RESPONSE_BYTES,
    rpcCaller = null
  } = {}) {
    const cfg = {
      host: String(host ?? "").trim(),
      port: Number(port),
      user,
      pass,
      useTls: Boolean(useTls),
      allowInsecureHttp: Boolean(allowInsecureHttp),
      timeoutMs: Number(timeoutMs),
      maxResponseBytes: Number(maxResponseBytes)
    };
    validateRpcConfig(cfg);
    this.nodeId = nodeId ? String(nodeId).trim() : "";
    this.operator = operator ? String(operator).trim() : "";
    this.provider = provider ? String(provider).trim() : "";
    this.config = cfg;
    this.rpcCaller = typeof rpcCaller === "function" ? rpcCaller : null;
  }

  async call(method, params = []) {
    // The relay only reads from the node. Any other method is refused here,
    // before it reaches the node, whatever the caller asks for.
    if (!READ_ONLY_METHODS.has(method)) throw new Error(`RPC method '${method}' is not allowed: the relay only reads from the node.`);
    if (this.rpcCaller) return this.rpcCaller(method, params);
    return httpJsonRpc(this.config, method, params);
  }
  getBlockchainInfo() { return this.call("getblockchaininfo", []); }
  getBlockHash(height) { return this.call("getblockhash", [Number(height)]); }
  getBlockHeader(blockHash, verbose = true) { return this.call("getblockheader", [String(blockHash), Boolean(verbose)]); }
  getTxOut(txid, vout, includeMempool = true) { return this.call("gettxout", [String(txid), Number(vout), Boolean(includeMempool)]); }
  scanTxOutsetStart(descriptors) { return this.call("scantxoutset", ["start", descriptors]); }
  getInfo() { return this.call("getinfo", []); }
  verifyMessage(address, signature, message) { return this.call("verifymessage", [String(address), String(signature), String(message)]); }
}

export {
  AuRpcClient,
  decimalAuToBaseUnits,
  parseJsonPreservingDecimals,
  materializeRpcNode,
  validateRpcConfig,
  BASE_UNITS_PER_AU,
  DEFAULT_MAX_RESPONSE_BYTES
};
