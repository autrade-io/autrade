#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks the relay against a real AU wallet/node on this machine. Read-only:
// it sends no coins and never asks for a private key or seed words.
//
//   node scripts/real-node-check.js                       (which RPC commands the node has)
//   node scripts/real-node-check.js --address <AU address>  (also a full proof with your signature)
//
// Options: --conf <path to aurumcoin.conf> (default %APPDATA%\AurumCoin\aurumcoin.conf),
//          --port <RPC port> (default: rpcport in the conf, else 21080).
import { readFileSync, existsSync } from "node:fs";
import { createInterface } from "node:readline/promises";
import { pathToFileURL } from "node:url";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { AuRpcClient } from "../src/au-rpc-client.js";
import { AuRelay, RelayError } from "../src/relay.js";
import { verifyAttestation } from "../src/attestation.js";

const COMMANDS = ["getblockchaininfo", "getinfo", "getbestblockhash", "scantxoutset", "gettxout", "verifymessage", "signmessage", "listunspent"];

/**
 * Reads key=value lines from aurumcoin.conf. Comments and blank lines are skipped.
 * @param {string} path Path to the conf file.
 * @returns {Object<string, string>} Settings; empty when the file is missing.
 * Security: the values (including rpcpassword) are returned, never printed.
 */
export function readConf(path) {
  const out = {};
  if (!path || !existsSync(path)) return out;
  for (const raw of readFileSync(path, "utf8").split(/\r?\n/)) {
    const line = raw.trim();
    const i = line.indexOf("=");
    if (!line || line.startsWith("#") || i < 0) continue;
    out[line.slice(0, i).trim()] = line.slice(i + 1).trim();
  }
  return out;
}

/**
 * Which commands the node knows, and which chain it is on.
 * @param {AuRpcClient} rpc Read-only client.
 * @returns {Promise<{commands: Object<string, boolean>, chain: string|null, blocks: number|null}>}
 * Never throws: a failed lookup shows as false or null.
 */
export async function probe(rpc) {
  const commands = {};
  for (const c of COMMANDS) {
    try {
      const help = await rpc.call("help", [c]);
      commands[c] = !/unknown command/i.test(String(help));
    } catch {
      commands[c] = false;
    }
  }
  let chain = null;
  let blocks = null;
  try {
    const i = await rpc.getBlockchainInfo();
    chain = i.chain; blocks = i.blocks;
  } catch {
    try { const i = await rpc.getInfo(); chain = i.testnet ? "test" : "main"; blocks = i.blocks; } catch { /* unknown */ }
  }
  return { commands, chain, blocks };
}

/**
 * One full proof. sign(message) returns the signature the user pasted.
 * Uses a throwaway relay key, so the attestation is good for this test only.
 * Falls back to the local wallet's listunspent when the node has no scantxoutset.
 * @param {object} opts rpc, address, sign (async function(message) -> signature),
 *   takerKey and log.
 * @returns {Promise<{eligible: boolean, counted: object, verify: string}>}
 * @throws {RelayError|Error} When the relay refuses the proof or the node fails.
 */
export async function proveOnce({ rpc, address, sign, takerKey, log = console.log }) {
  const relay = new AuRelay({ rpc, key: { kid: "local-check", secretKeyHex: bytesToHex(secp256k1.utils.randomSecretKey()) } });
  const c = relay.createChallenge({ address, takerKey });
  const signature = (await sign(c.message)).trim();
  let res;
  try {
    res = await relay.attest({ challengeId: c.challengeId, signature });
  } catch (err) {
    if (!(err instanceof RelayError) || err.code !== "NEED_OUTPOINTS") throw err;
    // This node has no scantxoutset. A real user's wallet would send its own
    // outpoints; here we read them from the local wallet (listunspent).
    log("The node has no scantxoutset; reading this address's coins from the local wallet (listunspent).");
    const list = await rpc.call("listunspent", [0, 9999999, [address]]);
    const outpoints = (list || []).map((u) => ({ txid: String(u.txid), vout: Number(u.vout) }));
    res = await relay.attest({ challengeId: c.challengeId, signature, outpoints });
  }
  const keys = relay.keysDocument().keys;
  const check = verifyAttestation(res.attestation, { keys, takerKey, nowSec: Math.floor(Date.now() / 1000) });
  return { eligible: res.attestation.eligible, counted: res.counted, verify: check.reason };
}

/**
 * Command-line entry: prints which RPC commands the node has and, with
 * --address, runs one full proof with a signature the user pastes.
 * Read-only: no coins are sent and no private key is asked for.
 */
async function main() {
  const args = process.argv.slice(2);
  /** The value after the command-line option name, if given. */
  const opt = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : undefined; };
  const confPath = opt("--conf") || `${process.env.APPDATA || "."}\\AurumCoin\\aurumcoin.conf`;
  const conf = readConf(confPath);
  const port = Number(opt("--port") || conf.rpcport || 21080);
  if (!conf.rpcuser) console.log(`Note: no rpcuser found in ${confPath}. Pass --conf with the right path if the node asks for a password.`);
  const rpc = new AuRpcClient({ host: "127.0.0.1", port, user: conf.rpcuser || "", pass: conf.rpcpassword || "", timeoutMs: 60000 });

  console.log("== 1. Node check ==");
  const p = await probe(rpc);
  for (const [c, ok] of Object.entries(p.commands)) console.log(`${c.padEnd(18)} ${ok ? "yes" : "NO"}`);
  console.log(`chain              ${p.chain}`);
  console.log(`blocks             ${p.blocks}`);

  const address = opt("--address");
  if (!address) { console.log("\nDone. To test a full proof, run again with --address <your AU address>."); return; }

  console.log(`\n== 2. Proof test ==`);
  console.log(`Address starts with: ${address[0]}  (length ${address.length})`);
  const takerKey = bytesToHex(secp256k1.getPublicKey(secp256k1.utils.randomSecretKey(), true));
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  const r = await proveOnce({
    rpc, address, takerKey,
    sign: async (message) => {
      console.log("\nSign this exact text in the AU wallet (Sign message tab), with the address above:\n");
      console.log(message);
      return rl.question("\nPaste the signature here and press Enter: ");
    }
  }).catch((err) => ({ error: err.code || err.message }));
  rl.close();
  console.log("\n== Result (send this part) ==");
  console.log(JSON.stringify(r, null, 2));
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => { console.error(`Error: ${e.message}`); process.exit(1); });
}
