#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Starts the AU balance relay on this computer, to try the AU discount
// screen of a local AuTrade preview (http://localhost:8080). For testing
// only; a public relay runs with src/server.js behind TLS.
//
// It reads rpcuser, rpcpassword and rpcport from the AurumCoin wallet's
// aurumcoin.conf and never prints the password. It looks for the file in
// this order: the AURUMCOIN_CONF setting,
// %APPDATA%\Aurumcoin\aurumcoin.conf, %APPDATA%\AurumCoin\aurumcoin.conf
// and ~/.aurumcoin/aurumcoin.conf.
//
// It keeps a test signing key and the daily-limit file in
// %LOCALAPPDATA%\AuTrade (or ~/.local/share/AuTrade). The key is a local
// test key: it is never published and no swap trusts it.
//
// When the AU node has no scantxoutset, it reads the address's coins with
// the local wallet's listunspent, as the holder's own wallet would. That
// works only for an address that belongs to the wallet on this computer.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay, RelayError } from "../src/relay.js";
import { createRelayServer } from "../src/server.js";
import { openSqliteVouchStore } from "../src/vouch-store.js";
import { readConf } from "./real-node-check.js";

const PORT = Number(process.env.AUTRADE_RELAY_PORT || 8787);
const ORIGINS = ["http://localhost:8080", "http://127.0.0.1:8080"];

/**
 * Places to look for aurumcoin.conf, in order (see the note at the top).
 * @param {object} [env] Environment (default process.env).
 * @param {string} [home] Home folder (default the user's).
 * @returns {string[]} Paths; they may not exist.
 */
export function confCandidates(env = process.env, home = homedir()) {
  const list = [];
  if (env.AURUMCOIN_CONF) list.push(env.AURUMCOIN_CONF);
  if (env.APPDATA) {
    list.push(join(env.APPDATA, "Aurumcoin", "aurumcoin.conf"));
    list.push(join(env.APPDATA, "AurumCoin", "aurumcoin.conf"));
  }
  list.push(join(home, ".aurumcoin", "aurumcoin.conf"));
  return list;
}

/**
 * Folder for the local test key and database; created if missing.
 * @returns {string} %LOCALAPPDATA%\AuTrade or ~/.local/share/AuTrade.
 */
function dataDir() {
  const base = process.env.LOCALAPPDATA || join(homedir(), ".local", "share");
  const dir = join(base, "AuTrade");
  mkdirSync(dir, { recursive: true });
  return dir;
}

/**
 * Loads the local test signing key, or creates one (mode 600) on first run.
 * @param {string} path Key file path.
 * @returns {{kid: string, secretKeyHex: string, validFrom: number}}
 * @throws {Error} When the file cannot be read or written, or is not JSON.
 */
function loadOrCreateKey(path) {
  if (!existsSync(path)) {
    const sk = secp256k1.utils.randomSecretKey();
    const key = { kid: "local-test", secret_key_hex: bytesToHex(sk), valid_from: Math.floor(Date.now() / 1000) };
    writeFileSync(path, JSON.stringify(key) + "\n", { mode: 0o600, flag: "wx" });
  }
  const k = JSON.parse(readFileSync(path, "utf8"));
  return { kid: k.kid, secretKeyHex: k.secret_key_hex, validFrom: k.valid_from ?? 0 };
}

/** Current local time as HH:MM:SS, for log lines. */
const stamp = () => new Date().toTimeString().slice(0, 8);
/** Prints one log line with a time stamp. */
const say = (line) => console.log(`[${stamp()}] ${line}`);

/**
 * Asks the AU node for its chain and height. Never throws.
 * @param {AuRpcClient} rpc Read-only client.
 * @returns {Promise<{node: string, chain?: string, blocks?: number}>} node is
 *   connected, wrong_chain, auth_failed or not_answering.
 */
export async function checkNode(rpc) {
  try {
    let info;
    try {
      info = await rpc.call("getblockchaininfo", []);
    } catch (err) {
      if (!/method not found|-32601/i.test(String(err && err.message))) throw err;
      // Older nodes have only getinfo.
      const old = await rpc.call("getinfo", []);
      info = { chain: old.testnet ? "test" : "main", blocks: old.blocks };
    }
    const chain = String(info.chain || "");
    return { node: chain === "main" ? "connected" : "wrong_chain", chain, blocks: Number(info.blocks) };
  } catch (err) {
    return { node: /authentication failed|HTTP 401/i.test(String(err && err.message)) ? "auth_failed" : "not_answering" };
  }
}

/**
 * One plain-English status line for the console.
 * @param {object} st Result of checkNode.
 * @param {number} port AU node RPC port.
 * @param {string} confPath Path of aurumcoin.conf (shown in hints).
 * @returns {string}
 */
export function describeNode(st, port, confPath) {
  switch (st.node) {
    case "connected": return `AU wallet: connected (AU main network, ${st.blocks} blocks).`;
    case "wrong_chain": return `AU wallet: NOT usable, it is on the "${st.chain}" network, not the AU main network.`;
    case "auth_failed": return `AU wallet: NOT connected, it refused rpcuser/rpcpassword from ${confPath}. Fix them, restart the AurumCoin wallet, then this window.`;
    default: return `AU wallet: NOT connected, nothing answers on port ${port}. Open the AurumCoin wallet, let it sync, and check server=1 in ${confPath}.`;
  }
}

/**
 * Wraps the relay for a local test: a node without scantxoutset can still be
 * used (the address's coins come from the wallet's listunspent), node
 * failures get a clear code, and each request prints one line without the
 * address.
 * Replaces createChallenge, attest, renew and unlink on the given relay.
 * @param {AuRelay} relay Relay to wrap (changed in place).
 * @param {AuRpcClient} rpc Read-only client, used for listunspent.
 * @param {object} [hooks] log(line) and onNodeError().
 * @returns {AuRelay} The same relay object.
 * Security: log lines never include the AU address or the signature.
 */
export function withLocalWalletCoins(relay, rpc, { log = () => {}, onNodeError = () => {} } = {}) {
  const addressByChallenge = new Map();
  const create = relay.createChallenge.bind(relay);
  const attest = relay.attest.bind(relay);
  /** Turns a node failure into the relay's error: auth failed or unavailable. */
  const nodeError = (err) => {
    onNodeError();
    const auth = /authentication failed|HTTP 401/i.test(String(err && err.message));
    return new RelayError(auth ? "NODE_AUTH_FAILED" : "NODE_UNAVAILABLE", 502);
  };
  relay.createChallenge = (args) => {
    try {
      const c = create(args);
      addressByChallenge.set(c.challengeId, args.address);
      if (addressByChallenge.size > 1000) addressByChallenge.clear();
      log("Message created for the app.");
      return c;
    } catch (err) {
      log(`Message refused: ${err.code || err.message}`);
      throw err;
    }
  };
  relay.attest = async (args) => {
    try {
      let out;
      try {
        out = await attest(args);
      } catch (err) {
        const address = addressByChallenge.get(args.challengeId);
        if (!(err instanceof RelayError) || err.code !== "NEED_OUTPOINTS" || args.outpoints || !address) throw err;
        const list = await rpc.call("listunspent", [0, 9999999, [address]]);
        const outpoints = (list || []).map((u) => ({ txid: String(u.txid), vout: Number(u.vout) }));
        if (outpoints.length === 0) log("The AurumCoin wallet on this computer lists no coins for that address.");
        out = await attest({ ...args, outpoints });
      }
      log(out.attestation.eligible
        ? "Verified and linked: the address holds 0.001 AU or more. No new signature needed next time."
        : out.waitForConfirmations
          ? "Signature good. The address has enough AU, but some of it is too new: it counts after 6 confirmations."
          : "Signature good, but the address holds less than 0.001 AU, so no discount.");
      return out;
    } catch (err) {
      const e = err instanceof RelayError ? (/^NODE_/.test(err.code) ? (onNodeError(), err) : err) : nodeError(err);
      log(`Verify failed: ${e.code}`);
      throw e;
    }
  };
  const renew = relay.renew.bind(relay);
  relay.renew = async (args) => {
    try {
      let out;
      try {
        out = await renew(args);
      } catch (err) {
        if (!(err instanceof RelayError) || err.code !== "NEED_OUTPOINTS" || args.outpoints) throw err;
        const list = await rpc.call("listunspent", [0, 9999999, [String(args.address)]]);
        out = await renew({ ...args, outpoints: (list || []).map((u) => ({ txid: String(u.txid), vout: Number(u.vout) })) });
      }
      log(out.attestation.eligible
        ? "Renewed without a new signature: still 0.001 AU or more."
        : out.waitForConfirmations
          ? "Renewed: enough AU, but some is too new (counts after 6 confirmations)."
          : "Renewed: the address now holds less than 0.001 AU, so no discount for now.");
      return out;
    } catch (err) {
      const e = err instanceof RelayError ? (/^NODE_/.test(err.code) ? (onNodeError(), err) : err) : nodeError(err);
      log(`Renew failed: ${e.code}`);
      throw e;
    }
  };
  const unlink = relay.unlink.bind(relay);
  relay.unlink = (args) => {
    const out = unlink(args);
    log(out.unlinked ? "Unlinked an AU address from a trading wallet." : "Unlink asked for a pair that was not linked.");
    return out;
  };
  return relay;
}

/**
 * Command-line entry: finds aurumcoin.conf, starts the relay on
 * 127.0.0.1:8787 for the local preview, and re-checks the node every 20 s.
 * Exits with a message when the conf file, its RPC settings or the port is
 * missing or taken. The RPC password is read but never printed.
 */
async function main() {
  const confPath = confCandidates().find((p) => existsSync(p));
  if (!confPath) {
    console.log("Could not find aurumcoin.conf. Looked in:");
    for (const p of confCandidates()) console.log(`  ${p}`);
    console.log("Set AURUMCOIN_CONF to its full path and start again.");
    process.exit(1);
  }
  const conf = readConf(confPath);
  console.log(`AurumCoin settings: ${confPath} (the password is read but never shown)`);
  if (!conf.rpcuser || !conf.rpcpassword) {
    console.log("That file has no rpcuser/rpcpassword. Add server=1, rpcuser=... and rpcpassword=..., restart the AurumCoin wallet, and start again.");
    process.exit(1);
  }
  const port = Number(conf.rpcport || 21080);
  const rpc = new AuRpcClient({ host: "127.0.0.1", port, user: conf.rpcuser, pass: conf.rpcpassword, timeoutMs: 60000 });

  let nodeState = await checkNode(rpc);
  /** Checks the node again and says so when its state changed. */
  const refresh = async () => {
    const next = await checkNode(rpc);
    if (next.node !== nodeState.node) say(describeNode(next, port, confPath));
    nodeState = next;
  };

  const dir = dataDir();
  const key = loadOrCreateKey(join(dir, "relay-key-local.json"));
  const vouchStore = await openSqliteVouchStore({ path: join(dir, "autrade-relay-local.db") });
  const relay = withLocalWalletCoins(new AuRelay({ rpc, key, vouchStore }), rpc, { log: say, onNodeError: () => { refresh(); } });
  const server = createRelayServer(relay, {
    allowedOrigins: ORIGINS,
    perMinute: 60,
    healthInfo: () => ({ node: nodeState.node, blocks: nodeState.blocks ?? null })
  });
  server.prependListener("request", (req) => {
    const origin = req.headers.origin;
    if (origin && !ORIGINS.includes(origin)) say(`A request came from ${origin}, which this service does not accept. Open the app at http://localhost:8080 .`);
  });
  server.on("error", (e) => {
    console.log(e.code === "EADDRINUSE" ? `Port ${PORT} is already in use. Is the AU discount service already running in another window?` : e.message);
    process.exit(1);
  });
  server.listen(PORT, "127.0.0.1", () => {
    console.log("");
    say(`AU discount service: RUNNING at http://127.0.0.1:${PORT} for the app at http://localhost:8080 .`);
    say(describeNode(nodeState, port, confPath));
    console.log("Keep this window open while you test. Close it to stop.");
    console.log("");
  });
  setInterval(refresh, 20000).unref();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => { console.error(e.message); process.exit(1); });
}
