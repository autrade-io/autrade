#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Writes the sale records as CSV, for the books (accountant). Read only.
//   node scripts/export-sales.js [path to autrade-sale.db] > sales.csv
import { SaleStore } from "../src/store.js";

const store = new SaleStore(process.argv[2] || process.env.AUTRADE_SALE_DB || "./autrade-sale.db");
/** Unix seconds -> ISO time text, or "" when empty. */
const iso = (t) => (t ? new Date(t * 1000).toISOString() : "");
const cols = ["order_id", "state", "created_utc", "paid_btc", "btc_txids", "au_amount", "au_txid", "delivered_utc", "note"];
/** Quotes a value for CSV. */
const esc = (v) => `"${String(v ?? "").replace(/"/g, '""')}"`;
console.log(cols.join(","));
for (const o of store.all()) {
  if (o.state === "expired" && o.paidSats === 0) continue;
  const btc = (o.paidSats / 1e8).toFixed(8);
  console.log([o.id, o.state, iso(o.createdAt), btc, o.payTxids.join(" "), o.state === "delivered" ? o.auAmount : "", o.auTxid ?? "", iso(o.deliveredAt), o.reviewReason ?? ""].map(esc).join(","));
}
store.close();
