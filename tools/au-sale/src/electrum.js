// A small Electrum protocol client (newline JSON-RPC over TCP or TLS), for our
// own Fulcrum/Electrum server on the VPS. Used read only: tip height, an
// address's history, and transactions.
import net from "node:net";
import tls from "node:tls";

export class ElectrumClient {
  constructor({ host, port, useTls = true, timeoutMs = 15000, rejectUnauthorized = true } = {}) {
    if (!host || !port) throw new Error("Electrum host and port are required.");
    this.opt = { host, port: Number(port), useTls, timeoutMs, rejectUnauthorized };
    this.sock = null;
    this.buf = "";
    this.nextId = 1;
    this.pending = new Map();
  }

  #connect() {
    if (this.sock && !this.sock.destroyed) return Promise.resolve();
    return new Promise((resolve, reject) => {
      const { host, port, useTls, rejectUnauthorized } = this.opt;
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

  #failAll(err) {
    for (const { reject, timer } of this.pending.values()) { clearTimeout(timer); reject(err); }
    this.pending.clear();
  }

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

  async request(method, params = []) {
    await this.#connect();
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => { this.pending.delete(id); reject(new Error("ELECTRUM_TIMEOUT")); }, this.opt.timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      this.sock.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
    });
  }

  async tipHeight() {
    const h = await this.request("blockchain.headers.subscribe", []);
    return Number(h.height);
  }

  /** [{tx_hash, height}] with height 0 or -1 for the mempool. */
  history(scriptHash) { return this.request("blockchain.scripthash.get_history", [scriptHash]); }

  /** Decoded transaction (vin with txid/vout, vout with value and scriptPubKey). */
  transaction(txid) { return this.request("blockchain.transaction.get", [txid, true]); }

  close() { if (this.sock) this.sock.destroy(); }
}

const satsOf = (value) => {
  // value is BTC as a JSON number; turn it into exact satoshis via its text.
  const s = typeof value === "string" ? value : value.toFixed(8);
  const [i, f = ""] = s.split(".");
  return BigInt(i) * 100000000n + BigInt((f + "00000000").slice(0, 8));
};
const addrOf = (spk) => (spk && (spk.address || (Array.isArray(spk.addresses) && spk.addresses.length === 1 ? spk.addresses[0] : null))) || null;

/**
 * Payments to one deposit address, in a shape the sale logic uses with any
 * backend: [{txid, sats, confirmations, payerAddresses}].
 */
export async function paymentsTo(backend, { address, scriptHash }) {
  const tip = await backend.tipHeight();
  const hist = await backend.history(scriptHash);
  const out = [];
  for (const h of Array.isArray(hist) ? hist.slice(0, 20) : []) {
    const tx = await backend.transaction(h.tx_hash);
    let sats = 0n;
    for (const o of tx.vout || []) if (addrOf(o.scriptPubKey) === address) sats += satsOf(o.value);
    if (sats === 0n) continue; // a spend from this address, not a payment to it
    const payers = new Set();
    for (const i of (tx.vin || []).slice(0, 50)) {
      if (!i.txid) continue;
      const prev = await backend.transaction(i.txid);
      const a = addrOf(prev.vout?.[i.vout]?.scriptPubKey);
      if (a) payers.add(a);
    }
    const height = Number(h.height);
    out.push({ txid: h.tx_hash, sats, confirmations: height > 0 ? tip - height + 1 : 0, payerAddresses: [...payers] });
  }
  return out;
}
