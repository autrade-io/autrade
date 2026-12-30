// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks that package.json, manifest.json (MCP bundle) and server.json (MCP
// Registry) agree, so a directory never lists a bundle that does not match.
// Used by build-mcpb.mjs and by test/release.test.js.

/** The tools the server registers (server.js), in the order it registers them. */
export const EXPECTED_TOOLS = ["get_status", "get_balances", "get_orderbook", "get_quote", "open_trade", "get_trade_status"];

/** Settings the server reads (index.js), as environment variable names. */
export const SETTINGS = ["AUTRADE_KDF_RPC_URL", "AUTRADE_KDF_USERPASS_FILE", "AUTRADE_MCP_MAX_TRADE_USD", "AUTRADE_MCP_TRADING", "AUTRADE_PRICES"];

const RELEASE_URL = "https://github.com/autrade-io/autrade/releases/download/";

/**
 * Lists every disagreement between the three release files.
 * @param {object} files pkg (package.json), manifest (manifest.json), server (server.json).
 * @returns {string[]} Problems in plain words; empty when all agree.
 */
export function checkRelease({ pkg, manifest, server }) {
  const p = [];
  const v = pkg.version;
  if (!/^\d+\.\d+\.\d+$/.test(v ?? "")) p.push(`package.json version "${v}" is not x.y.z`);
  if (manifest.version !== v) p.push(`manifest.json version ${manifest.version} is not ${v}`);
  if (server.version !== v) p.push(`server.json version ${server.version} is not ${v}`);
  if (pkg.mcpName !== server.name) p.push(`package.json mcpName ${pkg.mcpName} is not server.json name ${server.name}`);
  if (!/^[a-zA-Z0-9.-]+\/[a-zA-Z0-9._-]+$/.test(server.name ?? "")) p.push("server.json name is not namespace/name");
  if (!server.description || server.description.length > 100) p.push("server.json description must be 1 to 100 characters");
  if (manifest.name !== pkg.name) p.push(`manifest.json name ${manifest.name} is not ${pkg.name}`);
  if (manifest.license !== pkg.license) p.push("manifest.json and package.json licenses differ");

  const pkgs = server.packages ?? [];
  if (pkgs.length !== 1) p.push("server.json must list exactly one package");
  const mp = pkgs[0] ?? {};
  const want = `${RELEASE_URL}mcp-v${v}/autrade-mcp-${v}.mcpb`;
  if (mp.registryType !== "mcpb") p.push("server.json package must be an mcpb");
  if (mp.identifier !== want) p.push(`server.json package URL must be ${want}`);
  if (mp.version !== v) p.push(`server.json package version ${mp.version} is not ${v}`);
  if (mp.transport?.type !== "stdio") p.push("server.json package transport must be stdio");
  if (mp.fileSha256 !== undefined && !/^[a-f0-9]{64}$/.test(mp.fileSha256)) p.push("server.json fileSha256 is not a SHA-256");

  const envNames = (mp.environmentVariables ?? []).map((e) => e.name).sort();
  if (JSON.stringify(envNames) !== JSON.stringify([...SETTINGS].sort())) p.push(`server.json settings ${envNames.join(", ")} are not ${SETTINGS.join(", ")}`);
  const mEnv = Object.keys(manifest.server?.mcp_config?.env ?? {}).sort();
  if (JSON.stringify(mEnv) !== JSON.stringify([...SETTINGS].sort())) p.push(`manifest.json settings ${mEnv.join(", ")} are not ${SETTINGS.join(", ")}`);
  for (const [k, val] of Object.entries(manifest.server?.mcp_config?.env ?? {})) {
    const m = /^\$\{user_config\.([a-z_]+)\}$/.exec(val);
    if (!m || !manifest.user_config?.[m[1]]) p.push(`manifest.json ${k} does not point to a user_config entry`);
  }
  const mTools = (manifest.tools ?? []).map((t) => t.name);
  if (JSON.stringify(mTools) !== JSON.stringify(EXPECTED_TOOLS)) p.push(`manifest.json tools ${mTools.join(", ")} are not ${EXPECTED_TOOLS.join(", ")}`);
  if (manifest.server?.entry_point !== pkg.bin?.["autrade-mcp"]) p.push("manifest.json entry_point is not the package bin");
  return p;
}
