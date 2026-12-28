// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks how much AU an address holds in mature, confirmed UTXOs.
// Adapted from the earlier AuTrade integration_v1/au-utxo-verifier.js: exact decimals,
// script and address checks, coinbase maturity, and a chain-tip check so the
// answer comes from one block.
import { decimalAuToBaseUnits } from "./au-rpc-client.js";

const MAX_OUTPOINTS = 50;
/** Outputs a full scan checks, largest first. */
const MAX_SCAN_OUTPUTS = 100;

/**
 * Tells whether a node error means the RPC method does not exist.
 * @param {Error} err Error thrown by the RPC client.
 * @returns {boolean} True for "method not found" or JSON-RPC code -32601.
 */
function isMethodNotFound(err) {
  return /method not found|-32601/i.test(String(err && err.message));
}

/**
 * Reads the node's chain name, height and tip hash. Falls back to getinfo
 * plus getbestblockhash on older nodes without getblockchaininfo.
 * @param {object} rpc AU RPC client (read-only calls only).
 * @returns {Promise<{chain: string, height: number, tip: string}>}
 * @throws {Error} Any node error other than "method not found".
 */
async function chainState(rpc) {
  try {
    const info = await rpc.getBlockchainInfo();
    return { chain: String(info.chain || ""), height: Number(info.blocks), tip: String(info.bestblockhash || "").toLowerCase() };
  } catch (err) {
    if (!isMethodNotFound(err)) throw err;
    // Older nodes: getinfo + getbestblockhash.
    const info = await rpc.getInfo();
    const tip = await rpc.call("getbestblockhash", []);
    return { chain: info.testnet ? "test" : "main", height: Number(info.blocks), tip: String(tip || "").toLowerCase() };
  }
}

/**
 * Checks that an output script pays exactly one address, the expected one.
 * Supports both the newer "address" and the older "addresses" node formats.
 * @param {object} spk scriptPubKey object from gettxout.
 * @param {string} address AU address to match.
 * @returns {boolean}
 */
function spkMatches(spk, address) {
  if (!spk || typeof spk !== "object") return false;
  if (typeof spk.address === "string") return spk.address === address;
  return Array.isArray(spk.addresses) && spk.addresses.length === 1 && spk.addresses[0] === address;
}

/**
 * Returns { ok: true, matureBaseUnits, immatureBaseUnits, height, counts,
 * sourceMode, lowestConfirmations } or
 * { ok: false, reason }. immatureBaseUnits is AU in this address's confirmed
 * coins that do not have enough confirmations yet.
 * outpoints: optional [{txid, vout}] from the holder's own wallet (listunspent),
 * for nodes without scantxoutset. Only outputs the node confirms are counted.
 * @param {object} opts rpc (read-only AU RPC client), address, outpoints,
 *   minConfirmations (default 6), coinbaseMaturity (default 100) and
 *   expectedChain (default "main").
 * Only P2PKH outputs that pay the address are counted; mempool coins never are.
 * The chain tip is read before and after, so the total comes from one block.
 * @throws {Error} Node errors other than a missing scantxoutset method.
 */
export async function checkAuBalance({ rpc, address, outpoints = null, minConfirmations = 6, coinbaseMaturity = 100, expectedChain = "main" }) {
  const start = await chainState(rpc);
  if (start.chain !== expectedChain) return { ok: false, reason: "NODE_NOT_ON_AU_MAINNET" };

  let candidates = [];
  // full_scan: the node lists the address's coins itself (scantxoutset).
  // holder_outpoints: the holder named the coins; the node checks each one,
  // but a coin the holder left out is not counted.
  let sourceMode = "full_scan";
  if (Array.isArray(outpoints) && outpoints.length > 0) {
    sourceMode = "holder_outpoints";
    if (outpoints.length > MAX_OUTPOINTS) return { ok: false, reason: "TOO_MANY_OUTPOINTS" };
    const seen = new Set();
    for (const op of outpoints) {
      if (!op || typeof op.txid !== "string" || !/^[0-9a-fA-F]{64}$/.test(op.txid) || !Number.isSafeInteger(op.vout) || op.vout < 0) {
        return { ok: false, reason: "INVALID_OUTPOINT" };
      }
      const key = `${op.txid.toLowerCase()}:${op.vout}`;
      if (!seen.has(key)) {
        seen.add(key);
        candidates.push({ txid: op.txid.toLowerCase(), vout: op.vout });
      }
    }
  } else {
    let scan;
    try {
      scan = await rpc.scanTxOutsetStart([`addr(${address})`]);
    } catch (err) {
      if (isMethodNotFound(err)) return { ok: false, reason: "NEED_OUTPOINTS" };
      throw err;
    }
    if (!scan || !scan.success || !Array.isArray(scan.unspents)) return { ok: false, reason: "SCAN_FAILED" };
    // Largest outputs first, so many tiny outputs sent to the address (dust)
    // cannot push the real coins out of the checked part; each one checked
    // costs a node call, so at most MAX_SCAN_OUTPUTS are checked.
    candidates = scan.unspents
      .map((u) => ({ txid: String(u.txid), vout: Number(u.vout), amount: Number(String(u.amount ?? 0)) || 0 }))
      .sort((a, b) => b.amount - a.amount)
      .slice(0, MAX_SCAN_OUTPUTS)
      .map(({ txid, vout }) => ({ txid, vout }));
  }

  const counts = { counted: 0, immature: 0, missing: 0, other: 0 };
  let mature = 0n;
  let immature = 0n;
  let lowestConfirmations = null;
  for (const op of candidates) {
    // Confirmed chain only: mempool outputs never count.
    const txout = await rpc.getTxOut(op.txid, op.vout, false);
    if (!txout) { counts.missing++; continue; }
    const spk = txout.scriptPubKey || {};
    if (String(spk.type || "").toLowerCase() !== "pubkeyhash" || !spkMatches(spk, address)) { counts.other++; continue; }
    const confs = Number(txout.confirmations ?? 0);
    const needed = txout.coinbase ? Math.max(coinbaseMaturity, minConfirmations) : minConfirmations;
    let amount;
    try {
      amount = decimalAuToBaseUnits(String(txout.valueExact ?? txout.value));
    } catch {
      counts.other++;
      continue;
    }
    if (amount <= 0n) { counts.other++; continue; }
    if (!Number.isInteger(confs) || confs < needed) { counts.immature++; immature += amount; continue; }
    mature += amount;
    counts.counted++;
    if (lowestConfirmations === null || confs < lowestConfirmations) lowestConfirmations = confs;
  }

  const end = await chainState(rpc);
  if (end.tip !== start.tip || end.height !== start.height) return { ok: false, reason: "CHAIN_TIP_CHANGED_TRY_AGAIN" };
  return { ok: true, matureBaseUnits: mature, immatureBaseUnits: immature, height: end.height, counts, sourceMode, lowestConfirmations };
}
