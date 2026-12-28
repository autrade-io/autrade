#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Local demo for testing the app's "Get 0.001 AU" screen with no real money:
// a made-up BTC test chain in memory, a test-network key, and AU "sent" in
// dry-run mode (nothing leaves this computer). Pretend to pay with:
//   POST /demo/pay {"orderId":"ord_…"}   (pays 0.001 tBTC and adds 2 blocks)
import { AuSale } from "../src/sale.js";
import { SaleStore } from "../src/store.js";
import { createSaleServer } from "../src/server.js";
import { mockChain, testVpub } from "../test/fixtures/mocks.js";

const store = new SaleStore(":memory:");
const chain = mockChain();
chain.addrOfScriptHash = (sh) => store.all().find((o) => o.scriptHash === sh)?.btcAddress;
const sale = new AuSale({
  store, btc: chain, xpub: testVpub(),
  options: { saleOpen: true, sendMode: "dry_run", btcNetwork: "test", btcConfirmations: 2 },
  log: (m) => console.log(m)
});
await sale.syncBtc(); // reads the BTC height; orders need it
/**
 * Pretends a buyer paid an order on the in-memory test chain, mines 2
 * blocks and runs one sale round.
 * @param {object} req orderId and btc (amount, default "0.001").
 * @returns {Promise<object>} The order view after the round.
 */
const demoPay = async ({ orderId, btc = "0.001" }) => {
  const o = sale.getOrder(orderId);
  chain.pay(o.pay.btc_address, String(btc), { from: `tb1qdemo${orderId.slice(-6)}` });
  chain.mine(2);
  await sale.tick();
  return sale.getOrder(orderId);
};
const origins = (process.env.AUTRADE_SALE_ORIGINS || "http://localhost:8080,http://127.0.0.1:8080").split(",");
const port = Number(process.env.AUTRADE_SALE_PORT || 8788);
createSaleServer(sale, { allowedOrigins: origins, ordersPerHour: 100, demoPay }).listen(port, "127.0.0.1", () => {
  console.log(`AU sale DEMO on http://127.0.0.1:${port} (test network, dry run, no real money).`);
  console.log("Pretend to pay: POST /demo/pay {\"orderId\":\"ord_…\"}");
});
setInterval(() => sale.tick().catch((e) => console.log(e.message)), 5000);
