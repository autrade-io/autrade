// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// The files the MCP directories read (package.json, manifest.json, server.json)
// agree with each other and with the server, and the server starts with no
// engine password so a directory can list its tools.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import { checkRelease, EXPECTED_TOOLS, SETTINGS } from "../scripts/release-check.mjs";
import { createTools } from "../src/tools.js";
import { buildMcpServer } from "../src/server.js";
import { unconfiguredKdf, KdfError, engineDown } from "../src/kdf-client.js";
import { noPrices } from "../src/prices.js";

const root = fileURLToPath(new URL("..", import.meta.url));
const read = (f) => JSON.parse(readFileSync(join(root, f), "utf8"));
const files = () => ({ pkg: read("package.json"), manifest: read("manifest.json"), server: read("server.json") });
const entry = join(root, "src/index.js");

test("package.json, manifest.json and server.json agree", () => {
  assert.deepEqual(checkRelease(files()), []);
});

test("the release check catches a version, URL, name or description mismatch", () => {
  const f = files();
  f.manifest.version = "9.9.9";
  f.server.packages[0].identifier = "https://example.com/x.mcpb";
  f.pkg.mcpName = "io.github.someone/other";
  f.server.description = "x".repeat(101);
  const p = checkRelease(f).join("\n");
  assert.match(p, /manifest\.json version 9\.9\.9/);
  assert.match(p, /package URL must be/);
  assert.match(p, /mcpName/);
  assert.match(p, /1 to 100 characters/);
});

test("the release check catches settings and tools that drift", () => {
  const f = files();
  delete f.manifest.server.mcp_config.env.AUTRADE_PRICES;
  f.manifest.tools.pop();
  f.server.packages[0].fileSha256 = "not-a-hash";
  const p = checkRelease(f).join("\n");
  assert.match(p, /manifest\.json settings/);
  assert.match(p, /manifest\.json tools/);
  assert.match(p, /fileSha256/);
});

test("every setting in the listings is one the server reads", () => {
  const src = readFileSync(entry, "utf8");
  for (const s of SETTINGS) assert.ok(src.includes(`env.${s}`), `index.js does not read ${s}`);
});

test("the server registers exactly the tools the listings name", async () => {
  const mcp = buildMcpServer(createTools({ kdf: unconfiguredKdf(), prices: noPrices() }), { version: "0.2.0" });
  const [a, b] = InMemoryTransport.createLinkedPair();
  await mcp.connect(a);
  const client = new Client({ name: "release-test", version: "1.0.0" });
  await client.connect(b);
  try {
    const tools = (await client.listTools()).tools;
    assert.deepEqual(tools.map((t) => t.name), EXPECTED_TOOLS);
    for (const t of tools) assert.equal(t.annotations?.readOnlyHint, t.name !== "open_trade", `${t.name}: only open_trade may change anything`);
    const ot = tools.find((t) => t.name === "open_trade");
    assert.equal(ot.annotations.destructiveHint, true);
  } finally {
    await client.close();
  }
});

test("with no password the engine stand-in refuses every call, and still checks the URL", async () => {
  const k = unconfiguredKdf();
  assert.equal(k.configured, false);
  await assert.rejects(k.v2("orderbook", {}), (e) => e instanceof KdfError && e.errorType === "EngineNotConfigured" && engineDown(e));
  await assert.rejects(k.legacy("version"), /password is not set/);
  assert.throws(() => unconfiguredKdf("http://10.0.0.5:7783"), /this machine/);
});

test("stdio: with no password the server starts, lists its tools and reports the engine as not configured", async () => {
  const transport = new StdioClientTransport({ command: process.execPath, args: [entry], env: { AUTRADE_PRICES: "none" }, stderr: "pipe" });
  const client = new Client({ name: "release-test", version: "1.0.0" });
  try {
    await client.connect(transport);
    assert.equal(client.getServerVersion().version, files().pkg.version);
    assert.deepEqual((await client.listTools()).tools.map((t) => t.name), EXPECTED_TOOLS);
    const s = await client.callTool({ name: "get_status", arguments: {} });
    assert.equal(s.structuredContent.engine.reachable, false);
    assert.equal(s.structuredContent.engine.configured, false);
    const ob = await client.callTool({ name: "get_orderbook", arguments: { base: "ETH", rel: "USDC-ERC20" } });
    assert.equal(ob.isError, true);
    assert.equal(JSON.parse(ob.content[0].text).error, "EngineNotConfigured");
  } finally {
    await client.close();
  }
});

test("stdio: an engine address off this machine still stops the start, even with no password", () => {
  const r = spawnSync(process.execPath, [entry], { env: { AUTRADE_KDF_RPC_URL: "http://192.0.2.10:7783" }, input: "", encoding: "utf8", timeout: 10000 });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /this machine/);
});

test("no Hebrew in the server's code or file names", () => {
  const skip = new Set(["node_modules", "dist", "icon.png", "package-lock.json"]);
  const walk = (dir) => readdirSync(dir).flatMap((n) => (skip.has(n) ? [] : statSync(join(dir, n)).isDirectory() ? walk(join(dir, n)) : [join(dir, n)]));
  for (const f of walk(root)) {
    assert.ok(!/[\u0590-\u05FF]/.test(f), `Hebrew in file name ${f}`);
    assert.ok(!/[\u0590-\u05FF]/.test(readFileSync(f, "utf8")), `Hebrew in ${f}`);
  }
});
