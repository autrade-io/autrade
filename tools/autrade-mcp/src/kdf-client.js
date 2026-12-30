// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Talks to the swap engine (KDF) RPC on the owner's own machine.
// Loopback only: the engine RPC holds the wallet, so it must never be reached
// over a network. The RPC password is never returned or logged.

const LOOPBACK = new Set(["127.0.0.1", "localhost", "[::1]", "::1"]);

/** Error from the swap engine RPC, with the engine's error type and data. */
export class KdfError extends Error {
  /**
   * @param {string} message Error text (the RPC password is masked).
   * @param {object} [extra] errorType and data from the engine reply.
   */
  constructor(message, { errorType = null, data = null } = {}) {
    super(message);
    this.errorType = errorType;
    this.data = data;
  }
}

/** Minimal client for the owner's local swap engine RPC (loopback only). */
export class KdfClient {
  /**
   * @param {object} opts url (default http://127.0.0.1:7783), userpass (engine
   *   RPC password), timeoutMs (default 30000) and fetchImpl.
   * @throws {Error} When the URL is not http(s), is not on this machine, or
   *   userpass is missing.
   */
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

  /**
   * Posts one request to the engine, adding the RPC password.
   * @param {object} payload Request body without userpass.
   * @returns {Promise<object>} Parsed JSON reply.
   * @throws {KdfError} EngineUnreachable, BadResponse, or the engine's own
   *   error (with the password replaced by ***).
   */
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

  /**
   * Calls an mmrpc 2.0 method.
   * @param {string} method
   * @param {object} [params]
   * @returns {Promise<unknown>} The result field.
   * @throws {KdfError}
   */
  v2(method, params = {}) {
    return this.#post({ mmrpc: "2.0", method, params }).then((j) => j.result);
  }

  /**
   * Calls a legacy (v1) method; fields go at the top level of the request.
   * @param {string} method
   * @param {object} [fields]
   * @returns {Promise<object>} The whole reply.
   * @throws {KdfError}
   */
  legacy(method, fields = {}) {
    return this.#post({ method, ...fields });
  }
}

/**
 * Stand-in for KdfClient when the owner has not set the engine RPC password.
 * Every call fails with EngineNotConfigured, so the server can start and list
 * its tools but never reaches an engine.
 * @param {string} [url] Engine RPC URL; it is still checked to be on this machine.
 * @returns {{url: string, configured: false, v2: function(): Promise<never>, legacy: function(): Promise<never>}}
 * @throws {Error} When the URL is not http(s) or not on this machine.
 */
export function unconfiguredKdf(url = "http://127.0.0.1:7783") {
  const u = new URL(url);
  if (u.protocol !== "http:" && u.protocol !== "https:") throw new Error("Engine RPC URL must be http(s).");
  if (!LOOPBACK.has(u.hostname)) throw new Error("Engine RPC must be on this machine (127.0.0.1 or localhost).");
  const fail = () => Promise.reject(new KdfError("The engine RPC password is not set. The owner sets AUTRADE_KDF_USERPASS_FILE (or AUTRADE_KDF_USERPASS).", { errorType: "EngineNotConfigured" }));
  return { url: u.toString(), configured: false, v2: fail, legacy: fail };
}

/**
 * True when the error means no engine can be used at all (not reachable or
 * not configured), as opposed to the engine refusing one request.
 * @param {unknown} err
 * @returns {boolean}
 */
export function engineDown(err) {
  return err instanceof KdfError && (err.errorType === "EngineUnreachable" || err.errorType === "EngineNotConfigured");
}
