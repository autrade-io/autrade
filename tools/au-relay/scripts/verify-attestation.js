#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks an attestation the way a maker or engine would.
// Usage: node scripts/verify-attestation.js <attestation.json> <relay-keys.json> <takerKey hex>
import { readFileSync } from "node:fs";
import { verifyAttestation } from "../src/attestation.js";

const [attPath, keysPath, takerKey] = process.argv.slice(2);
if (!attPath || !keysPath || !takerKey) { console.error("Usage: verify-attestation.js <attestation.json> <relay-keys.json> <takerKey>"); process.exit(2); }
const att = JSON.parse(readFileSync(attPath, "utf8"));
const keys = JSON.parse(readFileSync(keysPath, "utf8")).keys;
const r = verifyAttestation(att.attestation ?? att, { keys, takerKey, nowSec: Math.floor(Date.now() / 1000) });
console.log(JSON.stringify(r));
process.exit(r.ok ? 0 : 1);
