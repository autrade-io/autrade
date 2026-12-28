// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// TEST ONLY: a mock AU node that speaks Bitcoin-style JSON-RPC over HTTP on
// 127.0.0.1. Unlike the old integration_v1 mock, verifymessage does real
// secp256k1 signature recovery, so the relay is tested against real crypto.
import http from "node:http";
import { createHash, randomBytes } from "node:crypto";
import { verifyMessage } from "./au-wallet.js";

/** sha256 hex of a string (mock block hashes and scripts). */
const h = (s) => createHash("sha256").update(String(s)).digest("hex");

/**
 * TEST ONLY. Starts a mock AU node on a random local port.
 * @param {object} [opts] chain, height, legacy (true hides getblockchaininfo
 *   and scantxoutset, like an old node), user and pass.
 * @returns {Promise<object>} state, port, user, pass, addUtxo(), mine(n) and close().
 */
export async function startMockAuNode({ chain = "main", height = 1000, legacy = false, user = "rpcuser", pass = "rpcpass" } = {}) {
  const state = { chain, height, legacy, utxos: new Map(), onTxOut: null, calls: {} };
  const tip = () => h(`${state.chain}:${state.height}`);

  /**
   * Adds one coin for an address.
   * @param {object} u address, amount, confirmations (default 10), coinbase, inMempool.
   * @returns {{txid: string, vout: number}}
   */
  function addUtxo({ address, amount, confirmations = 10, coinbase = false, inMempool = false }) {
    const txid = randomBytes(32).toString("hex");
    const u = { txid, vout: 0, address, amount: String(amount), coinbase, inMempool, height: inMempool ? null : state.height - confirmations + 1 };
    state.utxos.set(`${txid}:0`, u);
    return { txid, vout: 0 };
  }
  /** Confirmations of a mock coin at the current height (0 in mempool). */
  const confs = (u) => (u.height === null ? 0 : state.height - u.height + 1);

  const methods = {
    getblockchaininfo: () => ({ chain: state.chain, blocks: state.height, bestblockhash: tip(), chainwork: state.height.toString(16).padStart(64, "0") }),
    getinfo: () => ({ blocks: state.height, testnet: state.chain !== "main" }),
    getbestblockhash: () => tip(),
    help: ([cmd]) => (methods[cmd] && !(state.legacy && (cmd === "getblockchaininfo" || cmd === "scantxoutset")) ? `${cmd} ...` : `help: unknown command: ${cmd}`),
    listunspent: ([minconf, maxconf, addrs]) => [...state.utxos.values()].filter((u) => addrs.includes(u.address) && u.height !== null).map((u) => ({ txid: u.txid, vout: u.vout, address: u.address, amount: `__NUM__${u.amount}`, confirmations: confs(u) })),
    scantxoutset: ([action, descs]) => {
      if (action !== "start") throw { code: -8, message: "Invalid command" };
      const addr = /^addr\((.+)\)$/.exec(descs[0])?.[1];
      const unspents = [...state.utxos.values()].filter((u) => u.address === addr && u.height !== null)
        .map((u) => ({ txid: u.txid, vout: u.vout, amount: u.amount, height: u.height }));
      return { success: true, height: state.height, unspents };
    },
    gettxout: ([txid, vout, includeMempool]) => {
      if (state.onTxOut) state.onTxOut();
      const u = state.utxos.get(`${txid}:${vout}`);
      if (!u || (u.height === null && !includeMempool)) return null;
      return {
        bestblock: tip(),
        confirmations: confs(u),
        value: `__NUM__${u.amount}`,
        scriptPubKey: { hex: "76a914" + h(u.address).slice(0, 40) + "88ac", type: "pubkeyhash", addresses: [u.address] },
        coinbase: u.coinbase
      };
    },
    verifymessage: ([address, sig, message]) => {
      try {
        return verifyMessage(address, sig, message);
      } catch (e) {
        throw { code: -5, message: e.message };
      }
    }
  };

  const server = http.createServer((req, res) => {
    let body = "";
    req.on("data", (c) => (body += c));
    req.on("end", () => {
      const auth = req.headers.authorization || "";
      if (auth !== "Basic " + Buffer.from(`${user}:${pass}`).toString("base64")) { res.writeHead(401); res.end(); return; }
      const { id, method, params } = JSON.parse(body);
      state.calls[method] = (state.calls[method] || 0) + 1;
      let result = null, error = null;
      const legacyMissing = state.legacy && (method === "getblockchaininfo" || method === "scantxoutset");
      if (!methods[method] || legacyMissing) error = { code: -32601, message: "Method not found" };
      else {
        try { result = methods[method](params || []); } catch (e) { error = e; }
      }
      const text = JSON.stringify({ result, error, id }).replace(/"__NUM__(\d+(?:\.\d+)?)"/g, "$1");
      res.writeHead(error ? 500 : 200, { "Content-Type": "application/json" });
      res.end(text);
    });
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  return {
    state,
    port: server.address().port,
    user,
    pass,
    addUtxo,
    mine(n = 1) { state.height += n; },
    close: () => new Promise((r) => server.close(r))
  };
}
