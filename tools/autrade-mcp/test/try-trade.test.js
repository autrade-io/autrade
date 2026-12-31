// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// scripts/try-trade.mjs against the mock engine: it opens the trade only
// after YES, and follows it to the end.
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { startMockKdf } from "./fixtures/kdf-mock.js";

const script = fileURLToPath(new URL("../scripts/try-trade.mjs", import.meta.url));

/**
 * Runs try-trade, answers the YES prompt with `answer` if it comes, and
 * returns the exit code and all output.
 */
function tryTrade(kdf, answer, extra = {}) {
  const dir = mkdtempSync(join(tmpdir(), "autrade-try-"));
  const passFile = join(dir, "userpass");
  writeFileSync(passFile, kdf.userpass + "\n", { mode: 0o600 });
  const env = { PATH: process.env.PATH, AUTRADE_KDF_RPC_URL: kdf.url, AUTRADE_KDF_USERPASS_FILE: passFile, AUTRADE_MCP_MAX_TRADE_USD: "20", AUTRADE_MCP_TRADING: "on", AUTRADE_PRICES: "BTC=100000,ETH=3000,USDC=1", AUTRADE_TRY_POLL_MS: "5", ...extra };
  return new Promise((resolve) => {
    const p = spawn(process.execPath, [script, "--sell", "ETH", "--for", "USDC-ERC20", "--volume", "0.005"], { env });
    let text = "";
    let answered = false;
    p.stdout.on("data", (d) => {
      text += d;
      if (!answered && text.includes("Type YES")) { answered = true; p.stdin.end(answer + "\n"); }
    });
    p.stderr.on("data", (d) => { text += d; });
    p.on("close", (code) => resolve({ code, text }));
  });
}

test("try-trade: shows the quote, opens only after YES, and follows the swap to the end", async () => {
  const kdf = await startMockKdf({ bids: [2995] });
  try {
    kdf.state.swapEvents = ["Started", "Negotiated", "TakerFeeSent", "MakerPaymentReceived", "TakerPaymentSent", "MakerPaymentSpent", "Finished"];
    const no = await tryTrade(kdf, "no");
    assert.equal(no.code, 2, no.text);
    assert.match(no.text, /total cost up to/);
    assert.ok(!(kdf.state.sells ?? []).length, "nothing sold after no");
    const yes = await tryTrade(kdf, "YES");
    assert.equal(yes.code, 0, yes.text);
    assert.match(yes.text, /Finished: sent 0\.1 ETH, received 300 USDC-ERC20/);
    assert.equal(kdf.state.sells.length, 1);
    assert.equal(kdf.state.sells[0].order_type.type, "FillOrKill");
  } finally {
    await kdf.close();
  }
});

test("try-trade: with trading off it never asks and never sells", async () => {
  const kdf = await startMockKdf({ bids: [2995] });
  try {
    const r = await tryTrade(kdf, "YES", { AUTRADE_MCP_TRADING: "off" });
    assert.equal(r.code, 2);
    assert.match(r.text, /Blocked by: trading_off_by_owner/);
    assert.doesNotMatch(r.text, /Type YES/);
    assert.ok(!(kdf.state.sells ?? []).length);
  } finally {
    await kdf.close();
  }
});

test("try-trade: a FillOrKill that no offer answers stops with not matched, nothing paid", async () => {
  const kdf = await startMockKdf({ bids: [2995] });
  try {
    kdf.state.noSwap = true;
    const r = await tryTrade(kdf, "YES", { AUTRADE_TRY_MAX_POLLS: "50" });
    assert.equal(r.code, 2, r.text);
    assert.match(r.text, /Not matched: No offer matched/);
  } finally {
    await kdf.close();
  }
});
