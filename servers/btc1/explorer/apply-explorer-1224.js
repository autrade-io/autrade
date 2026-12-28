// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Applies the AuTrade explorer display choices of Dec 24 to eIquidus settings.json.
// Usage (on btc1): sudo /opt/node/bin/node apply-explorer-1224.js [path]
// Default path: /opt/autrade-explorer/settings.json. Keeps owner and mode.
const fs = require("fs");
const p = process.argv[2] || "/opt/autrade-explorer/settings.json";
const st = fs.statSync(p);
const s = JSON.parse(fs.readFileSync(p, "utf8"));

// set(path, value): sets a dotted key; stops with an error if the key is not
// already in the file, so a typo never adds a setting eIquidus ignores.
function set(path, value) {
  const parts = path.split(".");
  let o = s;
  for (const part of parts.slice(0, -1)) {
    if (!o || typeof o[part] !== "object") throw new Error("Setting not found: " + path);
    o = o[part];
  }
  const last = parts[parts.length - 1];
  if (!(last in o)) throw new Error("Setting not found: " + path);
  o[last] = value;
}

// AurumCoin has no masternodes, and the claim-address page is not needed.
set("masternodes_page.enabled", false);
set("claim_address_page.enabled", false);

// Top boxes (at most 5): supply, hashrate, difficulty, USD price, USD market cap.
const panels = {
  coin_supply_panel: 1, network_panel: 2, difficulty_panel: 3,
  usd_price_panel: 4, usd_market_cap_panel: 5,
  masternodes_panel: 0, logo_panel: 0, price_panel: 0, market_cap_panel: 0,
};
for (const [name, order] of Object.entries(panels)) {
  set("shared_pages.page_header.panels." + name + ".enabled", order > 0);
  set("shared_pages.page_header.panels." + name + ".display_order", order);
}

// Footer: one link, to aurumcoin.com, with the AurumCoin mark.
set("shared_pages.page_footer.social_links", [{
  enabled: true, tooltip_text: "Website", url: "https://aurumcoin.com",
  fontawesome_class: "", image_path: "/img/autrade/aurumcoin-link.png",
}]);

fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n", { mode: st.mode & 0o777 });
fs.chownSync(p, st.uid, st.gid);
console.log("Explorer settings updated: masternodes and claim pages off, boxes = supply, hashrate, difficulty, USD price, USD market cap; footer link = aurumcoin.com");
