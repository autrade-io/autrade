// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// JSON-RPC client for the sale's own AU hot wallet (an AurumCoin node wallet
// that holds only a small stock of AU). Only the calls the sale needs are
// allowed, so a bug here cannot, for example, dump keys or change settings.
import http from "node:http";
import https from "node:https";

const ALLOWED = new Set(["getblockchaininfo", "getbalances", "getbalance", "getwalletinfo", "validateaddress", "sendtoaddress", "gettransaction", "listtransactions"]);

/** Error the AU wallet node returned, with its JSON-RPC code in rpcCode. */
/**
 * An AU amount that goes into the request as a JSON number written exactly
 * as its decimal text (such as 0.001), never through a float.
 */
export class ExactAmount {
  /**
   * @param {string} decimal Up to 8 decimals, such as "0.001".
   * @throws {Error} When it is not a positive decimal with at most 8 decimals.
   */
  constructor(decimal) {
    const text = String(decimal).trim();
    if (!/^(?:0|[1-9]\d{0,15})(?:\.\d{1,8})?$/.test(text) || !/[1-9]/.test(text)) throw new Error(`Bad AU amount: ${text}`);
    this.text = text;
  }
}

/**
 * The JSON-RPC 1.0 request body. Each ExactAmount is written as a bare JSON
 * number with its own digits.
 * @param {number} id Request id.
 * @param {string} method
 * @param {Array} params
 * @returns {string}
 */
export function encodeRequest(id, method, params) {
  const marks = [];
  const json = JSON.stringify({ jsonrpc: "1.0", id, method, params }, (_k, v) => {
    if (v instanceof ExactAmount) { marks.push(v.text); return `__AUTRADE_EXACT_${marks.length - 1}__`; }
    return v;
  });
  return json.replace(/"__AUTRADE_EXACT_(\d+)__"/g, (_m, i) => marks[Number(i)]);
}

/** An error the AU node returned for an RPC call. */
export class RpcError extends Error {
  /**
   * @param {string} method RPC method that failed.
   * @param {{code: number, message: string}} error Node error object.
   */
  constructor(method, error) {
    super(`RPC error for ${method}: ${error && error.message}`);
    this.rpcCode = error && error.code;
  }
}

/** Client for the sale's AU hot wallet; only the methods in ALLOWED can be called. */
export class AuWalletRpc {
  /**
   * @param {object} opts host (default 127.0.0.1), port (default 11081), user,
   *   pass, wallet (named wallet, optional), useTls and timeoutMs (default 20000).
   * @throws {Error} When user or pass is missing, or a remote host is used without TLS.
   */
  constructor({ host = "127.0.0.1", port = 11081, user, pass, wallet = "", useTls = false, timeoutMs = 20000 }) {
    if (!user || !pass) throw new Error("AU wallet RPC user and password are required.");
    if (!useTls && !["127.0.0.1", "localhost", "::1"].includes(host)) throw new Error("A remote AU node needs TLS.");
    this.opt = { host, port: Number(port), user, pass, wallet, useTls, timeoutMs };
    this.id = 1;
  }

  /**
   * Calls one allowed wallet RPC method.
   * @param {string} method Must be in ALLOWED.
   * @param {Array} [params]
   * @returns {Promise<unknown>} The node's result.
   * @throws {Error} (as a rejected promise) for a method not allowed, HTTP 401,
   *   a bad answer, AU_WALLET_TIMEOUT or a transport error; RpcError for a node error.
   */
  call(method, params = []) {
    if (!ALLOWED.has(method)) return Promise.reject(new Error(`AU wallet method not allowed: ${method}`));
    const { host, port, user, pass, wallet, useTls, timeoutMs } = this.opt;
    const body = encodeRequest(this.id++, method, params);
    const path = wallet ? `/wallet/${encodeURIComponent(wallet)}` : "/";
    return new Promise((resolve, reject) => {
      const req = (useTls ? https : http).request({
        host, port, path, method: "POST", timeout: timeoutMs,
        headers: { "Content-Type": "application/json", Authorization: "Basic " + Buffer.from(`${user}:${pass}`).toString("base64") }
      }, (res) => {
        let text = "";
        res.setEncoding("utf8");
        res.on("data", (c) => { text += c; if (text.length > 4e6) req.destroy(); });
        res.on("end", () => {
          if (res.statusCode === 401) return reject(new Error("AU wallet RPC authentication failed (HTTP 401)."));
          let json;
          try { json = JSON.parse(text); } catch { return reject(new Error(`AU wallet RPC bad answer (HTTP ${res.statusCode}).`)); }
          if (json.error) return reject(new RpcError(method, json.error));
          resolve(json.result);
        });
      });
      // A timeout leaves us not knowing whether a send happened: the caller
      // must treat it as "maybe sent".
      req.on("timeout", () => req.destroy(new Error("AU_WALLET_TIMEOUT")));
      req.on("error", reject);
      req.end(body);
    });
  }

  /** @returns {Promise<string>} The node's chain name, such as "main". */
  async chain() { return String((await this.call("getblockchaininfo")).chain || ""); }

  /**
   * Spendable, confirmed AU as base units (1e-8).
   * Uses getbalances, or getbalance on older nodes.
   * @returns {Promise<bigint>}
   */
  async trustedBalanceBaseUnits() {
    let v;
    try { v = (await this.call("getbalances")).mine.trusted; } catch { v = await this.call("getbalance"); }
    const s = typeof v === "number" ? v.toFixed(8) : String(v);
    const [i, f = ""] = s.split(".");
    return BigInt(i) * 100000000n + BigInt((f + "00000000").slice(0, 8));
  }

  /**
   * Sends exactly `amount` (decimal string). The fee is paid on top, from the hot wallet.
   * @param {string} address AU address to pay.
   * @param {string} amount AU amount as a decimal string, at most 8 decimals.
   *   It goes into the request as a JSON number with exactly these digits.
   * @param {string} comment Wallet comment, used to find the send again.
   * @returns {Promise<string>} txid.
   * @throws {Error} For an amount that is not a positive decimal with at most
   *   8 decimals, or any RPC failure. A timeout may mean the coins were sent.
   */
  send(address, amount, comment) { return this.call("sendtoaddress", [address, new ExactAmount(amount), comment, "", false]); }

  /**
   * Finds earlier sends with this wallet comment, to check whether a send
   * already happened.
   * @param {string} comment Wallet comment.
   * @param {number} [count] How many recent transactions to scan (default 500).
   * @returns {Promise<object[]>} Matching send entries.
   */
  findByComment(comment, count = 500) {
    return this.call("listtransactions", ["*", count, 0, false]).then((list) => (list || []).filter((t) => t.comment === comment && t.category === "send"));
  }
}
