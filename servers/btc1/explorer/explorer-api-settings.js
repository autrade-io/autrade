// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// AuTrade explorer API page (Dec 25): turn off endpoints that do not fit
// AurumCoin (masternodes, votes, rich-list distribution, market price, peer
// list, the two summary calls that carry prices), turn off the Network page
// (it would publish other people's node IPs), and replace the eIquidus
// sample block, transaction and address with real ones from this AU node.
// The explorer's own pages keep working: eIquidus lets its own page requests
// through even when a public endpoint is off.
// Usage (on btc1): sudo /opt/node/bin/node explorer-api-settings.js [path] [on]
//   "on" turns the endpoints and the Network page back on (sample data stays the real AU one).
const fs = require("fs");
const http = require("http");
const p = process.argv[2] || "/opt/autrade-explorer/settings.json";
const on = process.argv[3] === "on";
const st = fs.statSync(p);
const s = JSON.parse(fs.readFileSync(p, "utf8"));

const OFF_RPC = ["getvotelist", "getmasternodecount"];
const OFF_EXT = ["getdistribution", "getcurrentprice", "getnetworkpeers", "getbasicstats", "getsummary",
                 "getmasternodelist", "getmasternoderewards", "getmasternoderewardstotal"];

// rpc(method, params): one call to the AU node with the explorer's own
// read settings (wallet.* in settings.json). Resolves to the result.
function rpc(method, params) {
  const w = s.wallet;
  const body = JSON.stringify({ jsonrpc: "1.0", id: "api-sample", method, params });
  return new Promise((resolve, reject) => {
    const req = http.request({ host: w.host, port: w.port, method: "POST", path: "/",
      auth: `${w.username}:${w.password}`, headers: { "Content-Type": "text/plain" }, timeout: 20000 }, (res) => {
      let d = ""; res.on("data", (c) => (d += c));
      res.on("end", () => { try { const j = JSON.parse(d); j.error ? reject(new Error(j.error.message)) : resolve(j.result); } catch (e) { reject(e); } });
    });
    req.on("error", reject); req.on("timeout", () => req.destroy(new Error("timeout")));
    req.end(body);
  });
}

// sample(): a recent block that has a normal (non-coinbase) transaction,
// that transaction, and an address it paid. Falls back to a coinbase.
async function sample() {
  const tip = await rpc("getblockcount", []);
  let fallback = null;
  for (let h = tip - 10; h > tip - 3000 && h > 0; h--) {
    const hash = await rpc("getblockhash", [h]);
    const b = await rpc("getblock", [hash, 2]);
    // Prefer a normal transaction; remember the first coinbase as a fallback.
    for (const tx of b.tx.length > 1 ? [b.tx[1]] : [b.tx[0]]) {
      const out = tx.vout.find((v) => v.scriptPubKey && (v.scriptPubKey.address || (v.scriptPubKey.addresses || [])[0]));
      if (!out) continue;
      const d = { blockindex: h, blockhash: hash, txhash: tx.txid,
                  address: out.scriptPubKey.address || out.scriptPubKey.addresses[0] };
      if (b.tx.length > 1) return d;
      if (!fallback) fallback = d;
    }
  }
  if (fallback) return fallback;
  throw new Error("no block with a usable transaction in the last 3000 blocks");
}

(async () => {
  for (const m of OFF_RPC) s.api_page.public_apis.rpc[m].enabled = on;
  for (const m of OFF_EXT) s.api_page.public_apis.ext[m].enabled = on;
  s.network_page.enabled = on;
  let note = "sample data kept";
  try {
    const d = await sample();
    s.api_page.sample_data = d;
    note = `sample block ${d.blockindex}, tx ${d.txhash.slice(0, 12)}..., address ${d.address}`;
  } catch (e) {
    note = `sample data NOT changed (${e.message})`;
  }
  fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n", { mode: st.mode & 0o777 });
  fs.chownSync(p, st.uid, st.gid);
  console.log(`Explorer API: ${OFF_RPC.length + OFF_EXT.length} endpoints and Network page ${on ? "ON" : "OFF"}; ${note}`);
})();
