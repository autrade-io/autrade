// Talks to the swap engine (KDF) RPC on the owner's own machine.
// Loopback only: the engine RPC holds the wallet, so it must never be reached
// over a network. The RPC password is never returned or logged.

const LOOPBACK = new Set(["127.0.0.1", "localhost", "[::1]", "::1"]);

export class KdfError extends Error {
  constructor(message, { errorType = null, data = null } = {}) {
    super(message);
    this.errorType = errorType;
    this.data = data;
  }
}

export class KdfClient {
  constructor({ url = "http://127.0.0.1:7783", userpass, timeoutMs = 30000, fetchImpl = globalThis.fetch } = {}) {
    const u = new URL(url);
    if (u.protocol !== "http:" && u.protocol !== "https:") throw new Error("Engine RPC URL must be http(s).");
    if (!LOOPBACK.has(u.hostname)) throw new Error("Engine RPC must be on this machine (127.0.0.1 or localhost).");
    if (!userpass || typeof userpass !== "string") throw new Error("Engine RPC password (userpass) is required.");
    this.url = u.toString();
    this.userpass = userpass;
    this.timeoutMs = timeoutMs;
    this.fetch = fetchImpl;
  }

  async #post(payload) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), this.timeoutMs);
    let res;
    try {
      res = await this.fetch(this.url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ...payload, userpass: this.userpass }),
        signal: ctrl.signal
      });
    } catch (err) {
      throw new KdfError(`Engine not reachable at ${this.url}`, { errorType: "EngineUnreachable" });
    } finally {
      clearTimeout(timer);
    }
    const text = await res.text();
    let json;
    try { json = JSON.parse(text); } catch { throw new KdfError(`Engine returned HTTP ${res.status} with no JSON`, { errorType: "BadResponse" }); }
    if (json && json.error) {
      const msg = String(json.error).split(this.userpass).join("***");
      throw new KdfError(msg, { errorType: json.error_type ?? null, data: json.error_data ?? null });
    }
    if (!res.ok) throw new KdfError(`Engine returned HTTP ${res.status}`, { errorType: "BadResponse" });
    return json;
  }

  v2(method, params = {}) {
    return this.#post({ mmrpc: "2.0", method, params }).then((j) => j.result);
  }

  legacy(method, fields = {}) {
    return this.#post({ method, ...fields });
  }
}
