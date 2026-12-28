#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Lists orders that wait for a person, and, when the AU wallet settings are
// set, looks in the hot wallet for a send with that order's comment. It only
// reads; it never sends, refunds or changes an order.
import { SaleStore, STATES } from "../src/store.js";
import { AuWalletRpc } from "../src/au-wallet-rpc.js";

const env = process.env;
const store = new SaleStore(env.AUTRADE_SALE_DB || "./autrade-sale.db");
const wallet = env.AUTRADE_SALE_AU_USER ? new AuWalletRpc({ host: env.AUTRADE_SALE_AU_HOST || "127.0.0.1", port: env.AUTRADE_SALE_AU_PORT || 11081, user: env.AUTRADE_SALE_AU_USER, pass: env.AUTRADE_SALE_AU_PASS, wallet: env.AUTRADE_SALE_AU_WALLET || "sale" }) : null;
const list = store.inStates([STATES.review, STATES.paid]);
if (!list.length) console.log("Nothing waits for review.");
for (const o of list) {
  let found = "";
  if (wallet && o.state === STATES.review) {
    try {
      const sends = await wallet.findByComment(`autrade-sale ${o.id}`);
      found = sends.length ? `wallet shows a send: ${sends.map((s) => s.txid).join(" ")}` : "wallet shows no send with this comment";
    } catch (e) { found = `wallet check failed: ${e.message}`; }
  }
  console.log(`${o.id}  ${o.state}  ${o.reviewReason ?? ""}  paid ${(o.paidSats / 1e8).toFixed(8)} BTC  txids ${o.payTxids.join(" ")}  AU ${o.auAddress}  ${found}`);
}
store.close();
