// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// AU node JSON-RPC client. Ported from the earlier AuTrade integration_v1/au-rpc-client.js.
// Keeps exact decimal values (valueExact) so AU amounts never pass through floats.
import http from "node:http";
import https from "node:https";

const BASE_UNITS_PER_AU = 100000000n;
const DEFAULT_MAX_RESPONSE_BYTES = 2 * 1024 * 1024;
const EXACT_DECIMAL_SYMBOL = Symbol("autradeExactDecimal");

/**
 * Wraps the raw text of a JSON number so it is never turned into a float.
 * @param {string} rawToken The number exactly as the node sent it.
 * @returns {object} Marker object holding the raw text.
 */
function createExactDecimalToken(rawToken) {
  return { [EXACT_DECIMAL_SYMBOL]: rawToken };
}

/**
 * Tells whether a value is a wrapped raw JSON number.
 * @param {unknown} val
 * @returns {boolean}
 */
function isExactDecimalToken(val) {
  return Boolean(val && typeof val === "object" && Object.prototype.hasOwnProperty.call(val, EXACT_DECIMAL_SYMBOL));
}

/**
 * Strict JSON parser that keeps every number as its raw text, so AU amounts
 * such as 0.00100000 are never rounded by a float.
 * @param {string} rawText Full JSON text of a node reply.
 * @returns {unknown} Parsed value; numbers come back as exact-decimal tokens
 *   (see materializeRpcNode). Objects have no prototype.
 * @throws {Error} On any syntax error, control character in a string,
 *   duplicate object key or trailing text.
 */
function parseJsonPreservingDecimals(rawText) {
  let pos = 0;
  const len = rawText.length;

  /** Moves the cursor past JSON whitespace. */
  function skipWs() {
    while (pos < len) {
      const c = rawText.charCodeAt(pos);
      if (c === 32 || c === 9 || c === 10 || c === 13) pos += 1;
      else break;
    }
  }

  /** Parses one JSON value at the cursor. Throws on unexpected input. */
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

  /** Parses a JSON string at the cursor, with escapes. Throws if unterminated. */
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

  /** Reads a JSON number at the cursor and returns it as a raw-text token. */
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

  /** Parses a JSON array at the cursor. */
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

  /** Parses a JSON object at the cursor. Throws on duplicate keys. */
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

/**
 * Turns the raw-number tokens of a parsed reply into plain values. Numbers
 * under known integer keys (blocks, height, vout, confirmations, version,
 * time, mediantime, code) become safe integers; all other numbers stay as
 * exact decimal strings. A string "value" is also copied to "valueExact".
 * @param {unknown} node Output of parseJsonPreservingDecimals.
 * @param {string|null} currentKey Object key the node sits under.
 * @returns {unknown} Plain JSON value.
 * @throws {Error} When an integer field is too large to be a safe integer.
 */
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

/**
 * Converts an exact AU decimal string (up to 8 decimals) to base units.
 * @param {string|bigint} value Decimal string such as "0.001", or base units.
 * @returns {bigint} Amount in base units (1 AU = 100,000,000).
 * @throws {Error} On negative values, non-decimal text or more than 8 decimals.
 */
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

/**
 * @param {string} host Host name or IP.
 * @returns {boolean} True for 127.0.0.1, localhost and ::1.
 */
function isLoopbackHost(host) {
  const h = String(host || "").trim().toLowerCase();
  return h === "127.0.0.1" || h === "localhost" || h === "::1";
}

/**
 * Checks an RPC connection config before any request is made.
 * Plain HTTP is allowed only to a loopback host unless allowInsecureHttp is set.
 * @param {object} cfg host, port, user, pass, useTls, allowInsecureHttp,
 *   timeoutMs (1..120000) and maxResponseBytes (1..64 MiB).
 * @returns {void}
 * @throws {Error} On a bad host, port, timeout or size limit, a non-loopback
 *   host without TLS, or a user without a password (or the reverse).
 */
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

/**
 * Sends one JSON-RPC 1.0 request over HTTP or HTTPS with Basic auth.
 * @param {object} cfg Validated connection config.
 * @param {string} method RPC method name.
 * @param {Array} params RPC parameters.
 * @returns {Promise<unknown>} The reply's result field.
 * @throws {Error} (as a rejected promise) on a node error, HTTP 401 or other
 *   non-2xx status, bad JSON, an id mismatch, a timeout, a transport error or
 *   a reply larger than maxResponseBytes. Error texts never include the password.
 */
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

/**
 * Read-only client for an AurumCoin node. Every call goes through
 * call(), which refuses any method outside READ_ONLY_METHODS.
 */
class AuRpcClient {
  /**
   * @param {object} opts nodeId, operator and provider (labels only), host
   *   (default 127.0.0.1), port (default 21080), user, pass, useTls,
   *   allowInsecureHttp, timeoutMs (default 5000), maxResponseBytes and
   *   rpcCaller (optional function(method, params) used instead of HTTP, for tests).
   * @throws {Error} When the config fails validateRpcConfig.
   */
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

  /**
   * Calls one read-only RPC method.
   * @param {string} method Must be in READ_ONLY_METHODS.
   * @param {Array} params
   * @returns {Promise<unknown>} The node's result.
   * @throws {Error} When the method is not read-only, or the request fails.
   * Security: no method that sends coins or changes the wallet can pass.
   */
  async call(method, params = []) {
    // The relay only reads from the node. Any other method is refused here,
    // before it reaches the node, whatever the caller asks for.
    if (!READ_ONLY_METHODS.has(method)) throw new Error(`RPC method '${method}' is not allowed: the relay only reads from the node.`);
    if (this.rpcCaller) return this.rpcCaller(method, params);
    return httpJsonRpc(this.config, method, params);
  }
  /** Calls getblockchaininfo. */
  getBlockchainInfo() { return this.call("getblockchaininfo", []); }
  /** Calls getblockhash for a height. */
  getBlockHash(height) { return this.call("getblockhash", [Number(height)]); }
  /** Calls getblockheader (verbose by default). */
  getBlockHeader(blockHash, verbose = true) { return this.call("getblockheader", [String(blockHash), Boolean(verbose)]); }
  /** Calls gettxout for one output; includeMempool defaults to true. */
  getTxOut(txid, vout, includeMempool = true) { return this.call("gettxout", [String(txid), Number(vout), Boolean(includeMempool)]); }
  /** Starts scantxoutset with the given descriptors and waits for the result. */
  scanTxOutsetStart(descriptors) { return this.call("scantxoutset", ["start", descriptors]); }
  /** Calls getinfo (older nodes). */
  getInfo() { return this.call("getinfo", []); }
  /** Calls verifymessage: checks a signed message against an AU address. */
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
