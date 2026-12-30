#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Builds the MCP bundle (.mcpb) that the MCP directories list, and the
// server.json that points to it, into dist/. Nothing is published here.
//
//   npm run build:mcpb
//
// Steps: check that every version and name agrees, copy the server into a
// clean folder, install only its runtime packages from package-lock.json
// (npm ci --omit=dev --ignore-scripts), validate and pack with the MCPB tool,
// write dist/server.json with the bundle's SHA-256, then unpack the bundle
// and start it over stdio to check that it lists its six tools.
//
// MCPB tool: MCPB_CLI if set (a path to its dist/cli/cli.js), else
// npx @anthropic-ai/mcpb@2.1.2.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { checkRelease, EXPECTED_TOOLS } from "./release-check.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");
const repoRoot = resolve(root, "../..");
const dist = join(root, "dist");
const MCPB_VERSION = "2.1.2";

const readJson = (p) => JSON.parse(readFileSync(p, "utf8"));

/**
 * Runs the MCPB tool with the given arguments.
 * @param {string[]} args
 * @returns {string} Its output.
 */
function mcpb(args) {
  const opts = { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] };
  if (process.env.MCPB_CLI) return execFileSync(process.execPath, [process.env.MCPB_CLI, ...args], opts);
  return execFileSync(process.platform === "win32" ? "npx.cmd" : "npx", ["--yes", `@anthropic-ai/mcpb@${MCPB_VERSION}`, ...args], { ...opts, shell: process.platform === "win32" });
}

/**
 * Starts the unpacked bundle over stdio with no engine password and checks
 * that it lists the expected tools and reports the engine as not configured.
 * @param {string} unpacked Folder with the unpacked bundle.
 * @param {string} version Expected server version.
 * @returns {Promise<void>}
 * @throws {Error} When a check fails.
 */
async function smokeTest(unpacked, version) {
  const sdk = (p) => pathToFileURL(join(unpacked, "node_modules/@modelcontextprotocol/sdk/dist/esm", p)).href;
  const { Client } = await import(sdk("client/index.js"));
  const { StdioClientTransport } = await import(sdk("client/stdio.js"));
  const transport = new StdioClientTransport({ command: process.execPath, args: [join(unpacked, "src/index.js")], env: { AUTRADE_PRICES: "none" }, stderr: "pipe" });
  const client = new Client({ name: "autrade-mcpb-check", version: "1.0.0" });
  try {
    await client.connect(transport);
    const info = client.getServerVersion();
    if (info?.version !== version) throw new Error(`bundle reports version ${info?.version}, expected ${version}`);
    const names = (await client.listTools()).tools.map((t) => t.name).sort();
    if (JSON.stringify(names) !== JSON.stringify([...EXPECTED_TOOLS].sort())) throw new Error(`bundle lists tools ${names.join(", ")}`);
    const s = await client.callTool({ name: "get_status", arguments: {} });
    if (s.structuredContent?.engine?.configured !== false) throw new Error("bundle without a password should report the engine as not configured");
  } finally {
    await client.close();
  }
}

async function main() {
  const pkg = readJson(join(root, "package.json"));
  const manifest = readJson(join(root, "manifest.json"));
  const server = readJson(join(root, "server.json"));
  const problems = checkRelease({ pkg, manifest, server });
  if (problems.length) throw new Error(`release files disagree:\n- ${problems.join("\n- ")}`);

  const version = pkg.version;
  const bundleName = `autrade-mcp-${version}.mcpb`;
  const work = mkdtempSync(join(tmpdir(), "autrade-mcpb-"));
  const stage = join(work, "stage");
  try {
    mkdirSync(stage);
    for (const f of ["src", "manifest.json", "icon.png", "package.json", "package-lock.json", "README.md", "LICENSE"]) cpSync(join(root, f), join(stage, f), { recursive: true });
    mkdirSync(join(stage, "scripts"));
    cpSync(join(root, "scripts/try-trade.mjs"), join(stage, "scripts/try-trade.mjs"));
    if (existsSync(join(repoRoot, "NOTICE"))) cpSync(join(repoRoot, "NOTICE"), join(stage, "NOTICE"));
    execFileSync(process.platform === "win32" ? "npm.cmd" : "npm", ["ci", "--omit=dev", "--ignore-scripts", "--no-audit", "--no-fund"], { cwd: stage, stdio: "inherit", shell: process.platform === "win32" });

    mcpb(["validate", join(stage, "manifest.json")]);
    mkdirSync(dist, { recursive: true });
    const out = join(dist, bundleName);
    rmSync(out, { force: true });
    mcpb(["pack", stage, out]);

    const sha = createHash("sha256").update(readFileSync(out)).digest("hex");
    const published = structuredClone(server);
    published.packages[0].fileSha256 = sha;
    writeFileSync(join(dist, "server.json"), JSON.stringify(published, null, 2) + "\n");
    writeFileSync(join(dist, "SHA256SUMS"), `${sha}  ${bundleName}\n`);

    const unpacked = join(work, "unpacked");
    mcpb(["unpack", out, unpacked]);
    await smokeTest(unpacked, version);

    console.log(`\nBuilt dist/${bundleName}\nSHA-256 ${sha}\nWrote dist/server.json and dist/SHA256SUMS. The bundle started and listed its ${EXPECTED_TOOLS.length} tools.`);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}

main().catch((e) => {
  console.error(`build-mcpb: ${e.message}`);
  process.exit(1);
});
