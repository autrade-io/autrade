#!/usr/bin/env node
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

function dataDir() {
  const base = process.env.LOCALAPPDATA || join(homedir(), ".local", "share");
  const dir = join(base, "AuTrade");
  mkdirSync(dir, { recursive: true });
  return dir;
}

function loadOrCreateKey(path) {
  if (!existsSync(path)) {
    const sk = secp256k1.utils.randomSecretKey();
    const key = { kid: "local-test", secret_key_hex: bytesToHex(sk), valid_from: Math.floor(Date.now() / 1000) };
    writeFileSync(path, JSON.stringify(key) + "\n", { mode: 0o600, flag: "wx" });
  }
  const k = JSON.parse(readFileSync(path, "utf8"));
  return { kid: k.kid, secretKeyHex: k.secret_key_hex, validFrom: k.valid_from ?? 0 };
}

/** Wraps the relay so a node without scantxoutset can still be used locally. */
export function withLocalWalletCoins(relay, rpc) {
  const addressByChallenge = new Map();
  const create = relay.createChallenge.bind(relay);
  const attest = relay.attest.bind(relay);
  relay.createChallenge = (args) => {
    const c = create(args);
    addressByChallenge.set(c.challengeId, args.address);
    if (addressByChallenge.size > 1000) addressByChallenge.clear();
    return c;
  };
  relay.attest = async (args) => {
    try {
      return await attest(args);
    } catch (err) {
      const address = addressByChallenge.get(args.challengeId);
      if (!(err instanceof RelayError) || err.code !== "NEED_OUTPOINTS" || args.outpoints || !address) throw err;
      const list = await rpc.call("listunspent", [0, 9999999, [address]]);
      const outpoints = (list || []).map((u) => ({ txid: String(u.txid), vout: Number(u.vout) }));
      return attest({ ...args, outpoints });
    }
  };
  return relay;
}

async function main() {
  const confPath = confCandidates().find((p) => existsSync(p));
  if (!confPath) {
    console.log("Could not find aurumcoin.conf. Looked in:");
    for (const p of confCandidates()) console.log(`  ${p}`);
    console.log("Set AURUMCOIN_CONF to its full path and start again.");
    process.exit(1);
  }
  const conf = readConf(confPath);
  console.log(`AurumCoin settings: ${confPath}`);
  if (!conf.rpcuser || !conf.rpcpassword) {
    console.log("That file has no rpcuser/rpcpassword. Add server=1, rpcuser=... and rpcpassword=..., restart the AurumCoin wallet, and start again.");
    process.exit(1);
  }
  const port = Number(conf.rpcport || 21080);
  const rpc = new AuRpcClient({ host: "127.0.0.1", port, user: conf.rpcuser, pass: conf.rpcpassword, timeoutMs: 60000 });
  try {
    let info;
    try {
      info = await rpc.call("getblockchaininfo", []);
    } catch {
      // Older nodes have only getinfo.
      const old = await rpc.call("getinfo", []);
      info = { chain: old.testnet ? "test" : "main", blocks: old.blocks };
    }
    console.log(`AurumCoin wallet answers on port ${port}: chain ${info.chain}, ${info.blocks} blocks.`);
  } catch {
    console.log(`The AurumCoin wallet does not answer on port ${port}. Open it, let it sync, and check server=1 in ${confPath}.`);
    console.log("The relay starts anyway; the AU discount screen will say it cannot check the AU network until the wallet answers.");
  }

  const dir = dataDir();
  const key = loadOrCreateKey(join(dir, "relay-key-local.json"));
  const vouchStore = await openSqliteVouchStore({ path: join(dir, "autrade-relay-local.db") });
  const relay = withLocalWalletCoins(new AuRelay({ rpc, key, vouchStore }), rpc);
  const server = createRelayServer(relay, { allowedOrigins: ORIGINS, perMinute: 60 });
  server.on("error", (e) => {
    console.log(e.code === "EADDRINUSE" ? `Port ${PORT} is already in use. Is the relay already running in another window?` : e.message);
    process.exit(1);
  });
  server.listen(PORT, "127.0.0.1", () => {
    console.log(`AU discount service running at http://127.0.0.1:${PORT} for http://localhost:8080.`);
    console.log("Keep this window open while you test. Close it to stop.");
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => { console.error(e.message); process.exit(1); });
}
