// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// A small Electrum protocol client (newline JSON-RPC over TCP or TLS), for our
// own Fulcrum/Electrum server on the VPS. Used read only: tip height, an
// address's history, and transactions.
import net from "node:net";
import tls from "node:tls";

/** Read-only Electrum client over one persistent TCP or TLS connection. */
export class ElectrumClient {
  /**
   * @param {object} opts host, port, useTls (default true), timeoutMs (default
   *   15000 per request) and rejectUnauthorized (default true: check the TLS certificate).
   * @throws {Error} When host or port is missing.
   */
  constructor({ host, port, useTls = true, timeoutMs = 15000, rejectUnauthorized = true } = {}) {
    if (!host || !port) throw new Error("Electrum host and port are required.");
    this.opt = { host, port: Number(port), useTls, timeoutMs, rejectUnauthorized };
    this.sock = null;
    this.buf = "";
    this.nextId = 1;
    this.pending = new Map();
  }

  /**
   * Opens the connection if it is not open yet.
   * @returns {Promise<void>}
   * @throws {Error} The socket error when the connection fails.
   */
  #connect() {
    if (this.sock && !this.sock.destroyed) return Promise.resolve();
    return new Promise((resolve, reject) => {
      const { host, port, useTls, rejectUnauthorized } = this.opt;
      /** Fails every waiting call and the connect itself. */
      const onError = (err) => { this.#failAll(err); reject(err); };
      const sock = useTls
        ? tls.connect({ host, port, servername: host, rejectUnauthorized }, () => resolve())
        : net.connect({ host, port }, () => resolve());
      sock.setEncoding("utf8");
      sock.once("error", onError);
      sock.on("data", (chunk) => this.#onData(chunk));
      sock.on("close", () => this.#failAll(new Error("ELECTRUM_CLOSED")));
      this.sock = sock;
    });
  }

  /** Rejects every pending request with err (used when the socket fails or closes). */
  #failAll(err) {
    for (const { reject, timer } of this.pending.values()) { clearTimeout(timer); reject(err); }
    this.pending.clear();
  }

  /**
   * Splits incoming text into JSON lines and settles the matching requests.
   * Cuts the connection if more than 8 MiB arrives without a newline.
   */
  #onData(chunk) {
    this.buf += chunk;
    if (this.buf.length > 8 * 1024 * 1024) { this.sock.destroy(); return; }
    let nl;
    while ((nl = this.buf.indexOf("\n")) >= 0) {
      const line = this.buf.slice(0, nl);
      this.buf = this.buf.slice(nl + 1);
      let msg;
      try { msg = JSON.parse(line); } catch { continue; }
      const p = this.pending.get(msg.id);
      if (!p) continue; // notifications are not used
      this.pending.delete(msg.id);
      clearTimeout(p.timer);
      if (msg.error) p.reject(new Error(`ELECTRUM_ERROR ${JSON.stringify(msg.error)}`));
      else p.resolve(msg.result);
    }
  }

  /**
   * Sends one Electrum request.
   * @param {string} method Electrum method name.
   * @param {Array} [params]
   * @returns {Promise<unknown>} The result.
   * @throws {Error} ELECTRUM_TIMEOUT, ELECTRUM_CLOSED, ELECTRUM_ERROR or a socket error.
   */
  async request(method, params = []) {
    await this.#connect();
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => { this.pending.delete(id); reject(new Error("ELECTRUM_TIMEOUT")); }, this.opt.timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      this.sock.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
    });
  }

  /** @returns {Promise<number>} Current block height of the server's chain. */
  async tipHeight() {
    const h = await this.request("blockchain.headers.subscribe", []);
    return Number(h.height);
  }

  /**
   * [{tx_hash, height}] with height 0 or -1 for the mempool.
   * @param {string} scriptHash Electrum script hash.
   * @returns {Promise<Array<{tx_hash: string, height: number}>>}
   */
  history(scriptHash) { return this.request("blockchain.scripthash.get_history", [scriptHash]); }

  /**
   * Decoded transaction (vin with txid/vout, vout with value and scriptPubKey).
   * @param {string} txid
   * @returns {Promise<object>}
   */
  transaction(txid) { return this.request("blockchain.transaction.get", [txid, true]); }

  /** Closes the connection. */
  close() { if (this.sock) this.sock.destroy(); }
}

/** BTC amount (JSON number or string) -> exact satoshis as a BigInt. */
const satsOf = (value) => {
  // value is BTC as a JSON number; turn it into exact satoshis via its text.
  const s = typeof value === "string" ? value : value.toFixed(8);
  const [i, f = ""] = s.split(".");
  return BigInt(i) * 100000000n + BigInt((f + "00000000").slice(0, 8));
};
/** The single address an output script pays, or null. */
const addrOf = (spk) => (spk && (spk.address || (Array.isArray(spk.addresses) && spk.addresses.length === 1 ? spk.addresses[0] : null))) || null;

/**
 * Payments to one deposit address, in a shape the sale logic uses with any
 * backend: [{txid, sats, confirmations, payerAddresses}].
 * Reads every history entry of the address and every input of each paying
 * transaction, so no payment and no paying address is missed. (Electrum
 * returns the whole history in one answer; there is no paging.)
 * payerAddresses are the addresses of the paying transaction's inputs.
 * @param {object} backend tipHeight(), history() and transaction() (an
 *   ElectrumClient or a test mock).
 * @param {object} target address and scriptHash of the deposit address.
 * @returns {Promise<Array<{txid: string, sats: bigint, height: number, confirmations: number, payerAddresses: string[]}>>}
 * @throws {Error} Backend errors.
 */
export async function paymentsTo(backend, { address, scriptHash }) {
  const tip = await backend.tipHeight();
  const hist = await backend.history(scriptHash);
  const out = [];
  for (const h of Array.isArray(hist) ? hist : []) {
    const tx = await backend.transaction(h.tx_hash);
    let sats = 0n;
    for (const o of tx.vout || []) if (addrOf(o.scriptPubKey) === address) sats += satsOf(o.value);
    if (sats === 0n) continue; // a spend from this address, not a payment to it
    const payers = new Set();
    for (const i of tx.vin || []) {
      if (!i.txid) continue;
      const prev = await backend.transaction(i.txid);
      const a = addrOf(prev.vout?.[i.vout]?.scriptPubKey);
      if (a) payers.add(a);
    }
    const height = Number(h.height);
    out.push({ txid: h.tx_hash, sats, height: height > 0 ? height : 0, confirmations: height > 0 ? tip - height + 1 : 0, payerAddresses: [...payers] });
  }
  return out;
}
