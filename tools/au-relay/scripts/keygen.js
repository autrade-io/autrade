#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Makes a new relay signing key. Run it on the relay machine itself.
// Usage: node scripts/keygen.js <kid> <output-key-file>
// Writes the secret to the file with mode 600 and prints only the public
// entry for /fees/relay-keys.json. Never commit or send the key file.
import { writeFileSync, existsSync } from "node:fs";
import { secp256k1 } from "@noble/curves/secp256k1.js";
import { bytesToHex } from "@noble/hashes/utils.js";

const [kid, out] = process.argv.slice(2);
if (!kid || !out) { console.error("Usage: node scripts/keygen.js <kid> <output-key-file>"); process.exit(1); }
if (existsSync(out)) { console.error(`${out} already exists; refusing to overwrite.`); process.exit(1); }
const sk = secp256k1.utils.randomSecretKey();
const validFrom = Math.floor(Date.now() / 1000);
writeFileSync(out, JSON.stringify({ kid, secret_key_hex: bytesToHex(sk), valid_from: validFrom }) + "\n", { mode: 0o600, flag: "wx" });
console.log(JSON.stringify({ kid, alg: "ES256K", public_key: bytesToHex(secp256k1.getPublicKey(sk, true)), valid_from: validFrom, valid_until: null }, null, 2));
