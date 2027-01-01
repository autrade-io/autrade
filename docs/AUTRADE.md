# AuTrade phase A: notes for developers

This repository is the AuTrade web wallet and DEX. It is a fork of the
open-source Gleec Wallet (GPL-3.0), which is built on the Komodo DeFi SDK
(MIT) and the Komodo DeFi Framework (KDF) swap engine.

## Base version and why

AuTrade has its own version number (`pubspec.yaml`). It started at `0.1.0`
for the phase A preview and is `0.2.0` from the 2027-0101 release; see
`docs/RELEASES.md` for how it moves. The upstream versions it is built on:

- Wallet: tag `0.9.6`.
- SDK: commit `240b9eb6f`, vendored into `sdk/` (it was a git submodule).
- KDF engine: `v3.0.0-beta`, commit `d56a7bc`, built from public source with
  the AuTrade patch in `engine/` (see `engine/README.md`). Downloading the
  upstream engine at build time is switched off.

Later wallet versions pin KDF commits whose source is not in the public KDF
repository, and their binaries are only on vendor-run servers. 0.9.6 is the
newest version whose engine can be built and checked from public source.
Fixes from 0.9.7 and later can be cherry-picked as needed.

## What changed from upstream

- **Network sources.** `sdk/packages/komodo_defi_framework/app_build/build_config.json`
  downloads KDF only from the public GitHub repository, with a pinned checksum.
  Coin configs are vendored and limited to BTC (SegWit), ETH and USDC (ERC-20).
  Runtime updates of coin configs and seed nodes are off and enforced in code
  (`komodo_asset_update_manager.dart`, `seed_node_service.dart`), so no remote
  file can change which coins or network the app uses.
- **Removed services.** Firebase and Matomo analytics, the geo-blocking
  service, the remote legal-document refresh, the update checker and the
  vendor price server (`enableKomodoPrice` now defaults to false).
- **Coming-soon page.** Fiat on-ramp, bridge and NFT routes show
  `lib/views/coming_soon/coming_soon_page.dart`, which links to autrade.io.
  Bridge and NFT are removed from the menus.
- **Branding.** Gold `#C59B27` for the logo and accents, charcoal `#1A1D20` for
  text and buttons, white background by default. Fonts: Montserrat (Latin
  and Cyrillic) with Heebo (Hebrew), Noto Sans Arabic and Noto Sans SC
  (Simplified Chinese) as fallbacks, all bundled under the SIL Open Font
  License. The two Noto fonts are subset to the glyphs the app uses (Arabic
  blocks; the characters in `zh.json` plus CJK punctuation), regular and bold
  only, to keep the download small. `web/flutter_bootstrap.js` points the
  engine's fallback-font lookup at this site, so a missing glyph never makes
  the browser contact a third-party font server.
- **Languages.** English (default), Spanish, French, German, Russian,
  Simplified Chinese, Arabic and Hebrew, in that order in the picker. The
  non-English files are machine-drafted and not yet reviewed by native
  speakers. The app always starts in
  English; the user picks a language from the picker at the bottom of the
  side menu, above the light/dark switch (in Settings on mobile), and the
  choice is remembered. Text lives in `assets/translations/*.json` (UTF-8).
  To add a language, add its JSON file, list its locale in `localeList`
  (`lib/app_config/app_config.dart`) and its native name in
  `lib/views/main_layout/widgets/language_picker.dart`. Missing keys fall
  back to English. Right-to-left languages switch the layout automatically.
- **Swap engine.** AuTrade's own KDF build: 0.10% taker fee to one fee key,
  no burn, and trading disabled until the real fee key is set. See
  `engine/README.md`.
- **Agents.** `web/llms.txt` and `web/agents/index.html`.
- **Legal.** The legal texts are in `assets/legal/`. The Terms of Service show in the app at `/settings/terms`
  and as a static page at `/terms/`. The static page is generated from
  `assets/legal/terms-of-service.md`; regenerate it with
  `python3 tools/md2terms.py assets/legal/terms-of-service.md web/help/index.html > web/terms/index.html`
  whenever the terms change.

## Licensing

The app is licensed under the GNU GPL v3.0 (see `LICENSE` and `NOTICE`).
The swap engine is based on the Komodo DeFi Framework, originally developed
by The SuperNET Developers and published under the GNU General Public License
(GPL-2.0 until June 2022). Its later versions came with an additional license
notice that adds restrictions to the GNU General Public License. As permitted
by section 7 of the GNU General Public License v3.0, AuTrade removes those
additional restrictions and does not include that notice. Every copyright
notice is kept, in the source files and in engine/LEGAL/COPYRIGHT.

## Known items before real-money use

1. **Trading fee key.** Done. The bundled engine is AuTrade's build (0.10%,
   no burn) with AuTrade's fee key,
   `026d382603180e55ffcd14fd02d5ef63e4dbbd926db50e19ea8b4e3c1a1d95136f`
   (BTC `1DmPUNdrnAMfE9KK58P3PQw169DXYNMh3P`, ETH and USDC
   `0x65a9eFdeA24bf2858A3064E1dB56eFc4D8701e47`). See `engine/README.md`.
2. **Network ID.** AuTrade runs its own network, netid 7979, apart from the
   Komodo-based order book on 6133, whose makers expect their own fee. The
   seed nodes are seed1.autrade.io and seed2.autrade.io (P2P tcp 39692,
   wss 39702; the engine derives both ports from the netid). AuTrade also
   needs its own makers to fill the order book.
3. **ETH and USDC transaction history** is not shown in phase A: no
   history service is called, and each coin links to the block explorer.
   An AuTrade-run indexer can be added later.
4. **The market-maker bot** is hidden in phase A
   (`autradeTradingBotAvailable`): no menu, setting or route, and it cannot
   start, even from an old saved setting.
5. NFT-related endpoints remain in code but are unreachable from the UI.

## Run locally on Windows

1. Install Git for Windows and Google Chrome.
2. Install Flutter 3.41.4 (stable) and add its `bin` folder to PATH.
3. In PowerShell:

   ```powershell
   git clone <this repository> C:\autrade-wallet
   cd C:\autrade-wallet
   flutter pub get --enforce-lockfile
   flutter run -d chrome
   ```

   The engine files are not stored in git. Build them from `engine/`, or
   unpack a released engine archive, into
   `sdk/packages/komodo_defi_framework/web/kdf/bin` first. Always set
   `$env:OVERRIDE_DEFI_API_DOWNLOAD = "false"` before `flutter run`, so the
   build does not replace them with the upstream engine.

## Build the web app

```bash
rm -rf build/web
flutter build web --release --csp --no-web-resources-cdn \
  --dart-define=COMMIT_HASH=$(git rev-parse --short=8 HEAD) \
  --dart-define=BUILD_DATE=$(date -u +%Y-%m-%d)
```

Start from an empty `build/web`: Flutter does not remove files left there
by earlier builds, such as assets that were deleted since. The two
`--dart-define` values fill the build date and commit shown in Settings. Without them both show "unknown".

The output in `build/web` is a static site. Serve it with any static file
server that sends `application/wasm` for `.wasm` files. On Windows,
`tools/serve-preview.ps1` serves `build/web` at http://localhost:8080.
A folder address without its closing slash, such as `/help`, is redirected
to `/help/`, so the static pages open instead of the app.

## Trading status

Trading is on: the bundled engine has AuTrade's fee key, and the app runs
on real networks with real funds. `web/fees/fees.json` (`trading_status`)
and `web/llms.txt` give the status for agents (`status: trading_enabled`,
`stage: live_real_funds`). A test checks that they agree. Build with
`--dart-define=AUTRADE_TRADING_ENABLED=false` to turn trading off; a strip
at the top of every screen then says trading is off.

## Tests

```bash
flutter test test_units/main.dart
```

## Test plan once the servers are up

Test 3, a real swap with the AuTrade fee, in three parts. Use small
amounts. Each part passes only if the client and the bot show no errors.

1. Base fee. Make a small swap at the standard 0.10% fee with no AU proof.
   The bot must check that the fee was paid to the fixed fee address.
2. AU discount. Link an AU address that holds at least 0.001 AU (with 6
   confirmations) and make a small swap as the taker. The swap form must
   say "AU discount: verified. This swap pays 0.05%.", the fee transaction
   must be 0.05% of the amount sent, and the bot (running the V4 engine)
   must accept the proof and the fee.
3. Fail-open. Stop or block the AU discount service, or make it time out,
   and make a small swap with the same linked address. The swap must go
   on at 0.10% with no error in the client or the bot. The app shows
   "AU discount service unavailable right now: standard 0.10% fee".

Also check that a proof that fails verification (bad signature, expired,
or made for another trading key) shows "not verified" at 0.10% and never
"verified".
