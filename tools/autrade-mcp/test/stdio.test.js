// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Runs the real entry point (src/index.js) over stdio, as an agent would.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import { startMockKdf } from "./fixtures/kdf-mock.js";

test("stdio: the server starts from settings and answers an agent", async () => {
  const kdf = await startMockKdf({ bids: [99500] });
  const dir = mkdtempSync(join(tmpdir(), "autrade-mcp-"));
  const passFile = join(dir, "userpass");
  writeFileSync(passFile, kdf.userpass + "\n", { mode: 0o600 });
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: [fileURLToPath(new URL("../src/index.js", import.meta.url))],
    env: { AUTRADE_KDF_RPC_URL: kdf.url, AUTRADE_KDF_USERPASS_FILE: passFile, AUTRADE_MCP_MAX_TRADE_USD: "750", AUTRADE_PRICES: "BTC=100000,ETH=3000,USDC=1" },
    stderr: "pipe"
  });
  const client = new Client({ name: "stdio-test", version: "1.0.0" });
  try {
    await client.connect(transport);
    const s = await client.callTool({ name: "get_status", arguments: {} });
    assert.equal(s.structuredContent.per_trade_limit_usd, 750);
    assert.equal(s.structuredContent.trading_status.open_trade_enabled, false);
    const o = await client.callTool({ name: "open_trade", arguments: { base: "BTC-segwit", rel: "USDC-ERC20", volume: "0.01" } });
    assert.deepEqual(o.structuredContent.blocked_by, ["over_trade_limit", "trading_off_by_owner"]);
  } finally {
    await client.close();
    await kdf.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test("stdio: AUTRADE_MCP_TRADING=on turns open_trade on, and other values leave it off", async () => {
  const kdf = await startMockKdf({ bids: [2995] });
  const dir = mkdtempSync(join(tmpdir(), "autrade-mcp-"));
  const passFile = join(dir, "userpass");
  writeFileSync(passFile, kdf.userpass + "\n", { mode: 0o600 });
  try {
    for (const [value, expected] of [["on", true], ["ON", true], ["off", false], ["maybe", false], ["", false]]) {
      const transport = new StdioClientTransport({
        command: process.execPath,
        args: [fileURLToPath(new URL("../src/index.js", import.meta.url))],
        env: { AUTRADE_KDF_RPC_URL: kdf.url, AUTRADE_KDF_USERPASS_FILE: passFile, AUTRADE_MCP_MAX_TRADE_USD: "750", AUTRADE_MCP_TRADING: value, AUTRADE_PRICES: "BTC=100000,ETH=3000,USDC=1" },
        stderr: "pipe"
      });
      const client = new Client({ name: "stdio-test", version: "1.0.0" });
      try {
        await client.connect(transport);
        const s = await client.callTool({ name: "get_status", arguments: {} });
        assert.equal(s.structuredContent.trading_status.open_trade_enabled, expected, `AUTRADE_MCP_TRADING=${value}`);
      } finally {
        await client.close();
      }
    }
    assert.ok(!(kdf.state.sells ?? []).length);
  } finally {
    await kdf.close();
    rmSync(dir, { recursive: true, force: true });
  }
});
