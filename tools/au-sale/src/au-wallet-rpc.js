// JSON-RPC client for the sale's own AU hot wallet (an AurumCoin node wallet
// that holds only a small stock of AU). Only the calls the sale needs are
// allowed, so a bug here cannot, for example, dump keys or change settings.
import http from "node:http";
import https from "node:https";

const ALLOWED = new Set(["getblockchaininfo", "getbalances", "getbalance", "getwalletinfo", "validateaddress", "sendtoaddress", "gettransaction", "listtransactions"]);

export class RpcError extends Error {
  constructor(method, error) {
    super(`RPC error for ${method}: ${error && error.message}`);
    this.rpcCode = error && error.code;
  }
}

export class AuWalletRpc {
  constructor({ host = "127.0.0.1", port = 11081, user, pass, wallet = "", useTls = false, timeoutMs = 20000 }) {
    if (!user || !pass) throw new Error("AU wallet RPC user and password are required.");
    if (!useTls && !["127.0.0.1", "localhost", "::1"].includes(host)) throw new Error("A remote AU node needs TLS.");
    this.opt = { host, port: Number(port), user, pass, wallet, useTls, timeoutMs };
    this.id = 1;
  }

  call(method, params = []) {
    if (!ALLOWED.has(method)) return Promise.reject(new Error(`AU wallet method not allowed: ${method}`));
    const { host, port, user, pass, wallet, useTls, timeoutMs } = this.opt;
    const body = JSON.stringify({ jsonrpc: "1.0", id: this.id++, method, params });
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

  async chain() { return String((await this.call("getblockchaininfo")).chain || ""); }

  /** Spendable, confirmed AU as base units (1e-8). */
  async trustedBalanceBaseUnits() {
    let v;
    try { v = (await this.call("getbalances")).mine.trusted; } catch { v = await this.call("getbalance"); }
    const s = typeof v === "number" ? v.toFixed(8) : String(v);
    const [i, f = ""] = s.split(".");
    return BigInt(i) * 100000000n + BigInt((f + "00000000").slice(0, 8));
  }

  /** Sends exactly `amount` (decimal string). The fee is paid on top, from the hot wallet. */
  send(address, amount, comment) { return this.call("sendtoaddress", [address, Number(amount), comment, "", false]); }

  findByComment(comment, count = 500) {
    return this.call("listtransactions", ["*", count, 0, false]).then((list) => (list || []).filter((t) => t.comment === comment && t.category === "send"));
  }
}
