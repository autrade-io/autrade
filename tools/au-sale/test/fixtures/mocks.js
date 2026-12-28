// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// TEST ONLY: a test-network account key, an in-memory BTC chain, a TCP
// Electrum server over it, and a fake AU hot wallet.
import net from "node:net";
import { randomBytes } from "node:crypto";
import { pbkdf2 } from "@noble/hashes/pbkdf2.js";
import { hmac } from "@noble/hashes/hmac.js";
import { sha512 } from "@noble/hashes/sha2.js";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex, concatBytes, hexToBytes } from "@noble/hashes/utils.js";
import { base58check } from "../../src/btc-watch.js";
import { RpcError } from "../../src/au-wallet-rpc.js";

/**
 * vpub for m/84'/1'/0' of the BIP39 "abandon … about" test phrase. Testnet only.
 * @returns {string} vpub text.
 */
export function testVpub() {
  const mnemonic = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about";
  const seed = pbkdf2(sha512, new TextEncoder().encode(mnemonic), new TextEncoder().encode("mnemonic"), { c: 2048, dkLen: 64 });
  const N = secp256k1.Point.CURVE().n;
  let I = hmac(sha512, new TextEncoder().encode("Bitcoin seed"), seed);
  let k = BigInt("0x" + bytesToHex(I.slice(0, 32)));
  let c = I.slice(32);
  const idx = [0x80000054, 0x80000001, 0x80000000];
  for (const i of idx) {
    const kb = hexToBytes(k.toString(16).padStart(64, "0"));
    I = hmac(sha512, c, concatBytes(Uint8Array.of(0), kb, Uint8Array.of(i >>> 24, (i >>> 16) & 0xff, (i >>> 8) & 0xff, i & 0xff)));
    k = (BigInt("0x" + bytesToHex(I.slice(0, 32))) + k) % N;
    c = I.slice(32);
  }
  const pub = secp256k1.getPublicKey(hexToBytes(k.toString(16).padStart(64, "0")), true);
  const payload = concatBytes(hexToBytes("045f1cf6"), Uint8Array.of(3), new Uint8Array(4), Uint8Array.of(0x80, 0, 0, 0), c, pub);
  return base58check(payload);
}

/** An in-memory chain: pay(address, btc, {from}) makes a tx; mine(n) adds blocks. */
export function mockChain() {
  const txs = new Map();
  const byAddr = new Map();
  const state = { height: 100, fail: false };
  /** Adds an unconfirmed transaction and indexes its outputs by address; returns its txid. */
  function addTx(vout, vin = []) {
    const txid = randomBytes(32).toString("hex");
    txs.set(txid, { txid, vin, vout, height: 0 });
    for (const o of vout) {
      const a = o.scriptPubKey.address;
      if (!byAddr.has(a)) byAddr.set(a, []);
      byAddr.get(a).push(txid);
    }
    return txid;
  }
  const chain = {
    state,
    /**
     * Pays btc to address from a made-up funding transaction.
     * @returns {string} txid of the payment.
     */
    pay(address, btc, { from = "tb1qpayerxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", confirmations = 0 } = {}) {
      const funding = addTx([{ value: 1, n: 0, scriptPubKey: { address: from } }]);
      txs.get(funding).height = state.height;
      const txid = addTx([{ value: Number(btc), n: 0, scriptPubKey: { address } }, { value: 0.5, n: 1, scriptPubKey: { address: from } }], [{ txid: funding, vout: 0 }]);
      if (confirmations > 0) txs.get(txid).height = state.height - confirmations + 1;
      return txid;
    },
    /** Adds n blocks; unconfirmed transactions confirm in the first new block. */
    mine(n = 1) {
      state.height += n;
      for (const t of txs.values()) if (t.height === 0) t.height = state.height - n + 1;
    },
    // The backend interface the sale uses (same as ElectrumClient).
    async tipHeight() { if (state.fail) throw new Error("down"); return state.height; },
    async history(scriptHash) {
      if (state.fail) throw new Error("down");
      const addr = chain.addrOfScriptHash?.(scriptHash);
      return (byAddr.get(addr) || []).map((id) => ({ tx_hash: id, height: txs.get(id).height }));
    },
    async transaction(txid) { if (state.fail) throw new Error("down"); const t = txs.get(txid); return { txid, vin: t.vin, vout: t.vout }; },
    addrOfScriptHash: null
  };
  return chain;
}

/**
 * Electrum server over a mockChain (newline JSON-RPC over plain TCP).
 * @param {object} chain A mockChain.
 * @returns {Promise<{port: number, close: function(): Promise<void>}>}
 */
export async function startMockElectrum(chain) {
  const server = net.createServer((sock) => {
    let buf = "";
    sock.setEncoding("utf8");
    sock.on("data", async (d) => {
      buf += d;
      let nl;
      while ((nl = buf.indexOf("\n")) >= 0) {
        const line = buf.slice(0, nl);
        buf = buf.slice(nl + 1);
        const { id, method, params } = JSON.parse(line);
        let result;
        if (method === "blockchain.headers.subscribe") result = { height: await chain.tipHeight(), hex: "00" };
        else if (method === "blockchain.scripthash.get_history") result = await chain.history(params[0]);
        else if (method === "blockchain.transaction.get") result = await chain.transaction(params[0]);
        sock.write(JSON.stringify({ jsonrpc: "2.0", id, result }) + "\n");
      }
    });
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  return { port: server.address().port, close: () => new Promise((r) => server.close(r)) };
}

/**
 * A fake AU hot wallet with the AuWalletRpc methods the sale uses.
 * @param {object} [opts] balance (AU, default 1) and chain (default "main").
 * @returns {object} Wallet with sends (list) and failNext ("timeout" or "rpc").
 */
export function mockAuWallet({ balance = 1, chain = "main" } = {}) {
  const w = {
    balance, chainName: chain, sends: [], failNext: null,
    async chain() { return w.chainName; },
    async trustedBalanceBaseUnits() { return BigInt(Math.round(w.balance * 1e8)); },
    async send(address, amount, comment) {
      if (w.failNext === "timeout") { w.failNext = null; throw new Error("AU_WALLET_TIMEOUT"); }
      if (w.failNext === "rpc") { w.failNext = null; throw new RpcError("sendtoaddress", { code: -6, message: "Insufficient funds" }); }
      w.sends.push({ address, amount, comment });
      w.balance -= Number(amount) + 0.0001;
      return randomBytes(32).toString("hex");
    }
  };
  return w;
}
