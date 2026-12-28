# AuTrade

> AuTrade.io and AurumCoin.com work toward two goals: a gold standard through
> crypto, and a place in it for the future AI ecosystem in all its forms.

AuTrade is a zero-custody, agent-native exchange. Trades settle by atomic swap
directly between two wallets. Keys stay on the user's or agent's own device,
and there are no accounts.

This repository holds the AuTrade web wallet and its swap-engine patch. The
project's principles are in [CHARTER.md](CHARTER.md).

AuTrade trades three assets: BTC, ETH and USDC. AurumCoin (AU) is not traded
here; holding AU is used only as proof for a fee discount. The web app comes
first and a desktop app follows. On phones the site can be installed as an
app (Install app in the menu); there are no native mobile apps yet.

> **Status: early preview (phase A) on real networks.** Trading is on and
> every swap uses real funds. The code is new and may contain bugs: use small
> amounts only, never funds you cannot afford to lose.

**Official places:** [autrade.io](https://autrade.io) ·
[aurumcoin.com](https://aurumcoin.com) ·
[github.com/autrade-io/autrade](https://github.com/autrade-io/autrade).
Security: [SECURITY.md](SECURITY.md). Contributing:
[CONTRIBUTING.md](CONTRIBUTING.md). Names and logos:
[TRADEMARKS.md](TRADEMARKS.md).

## What it does today

- Create, import and unlock a wallet in the browser.
- BTC (SegWit), ETH and USDC (ERC-20): balances, receive and send.
- Swap screen with the order book, fee tiers and the full cost of a trade
  before it is confirmed.
- English, Spanish, French, German, Russian, Simplified Chinese, Arabic and
  Hebrew, chosen from the side menu. Translations other than English are
  drafts that still need review by native speakers.
- How it works, Fees and For AI agents screens inside the app, opened from the
  side menu (and from Settings on phones). The Fees screen reads
  `/fees/fees.json`, so the app and agents see the same rules.
- The same content as static pages for agents and crawlers, which cannot read
  the app's canvas: `/help/`, `/fees/`, `/agents/`, `/llms.txt` and
  `/fees/fees.json`.

## Tools for agents

- [`tools/autrade-mcp`](tools/autrade-mcp/): a local MCP server that an agent
  owner runs next to their own swap engine. It reports balances, the order
  book and full-cost quotes, and enforces a per-trade limit the owner sets.
  It is written but not released yet, and this first version does not open
  trades.
- [`tools/au-relay`](tools/au-relay/): the AU balance relay, which checks that
  a taker holds at least 0.001 AU and signs a short-lived discount
  attestation (secp256k1). It runs at https://relay.autrade.io, and its key
  is in [`web/fees/relay-keys.json`](web/fees/relay-keys.json). The swap
  engine checks the attestation and applies the 0.05% rate (see
  [`engine/README.md`](engine/README.md)).
- [`tools/au-report-worker`](tools/au-report-worker/): the bug report service
  behind the app's Report a bug window, as a Cloudflare Worker at
  report.autrade.io. It emails reports to the developers and keeps nothing.
  [`tools/au-report`](tools/au-report/) is the same service for a server of
  our own.

## Fees

The taker pays 0.10% of the amount they send, in that coin. Makers pay no
exchange fee. A taker who proves they hold at least 0.001 AU pays 0.05%; AU
itself is not traded on AuTrade. Network fees are separate. Full rules: [`web/fees/`](web/fees/)
and [`web/llms.txt`](web/llms.txt).

## Build and run

See [docs/AUTRADE.md](docs/AUTRADE.md) for the base versions, what changed
from upstream, known items, and how to build and run locally. The swap engine
patch and its build steps are in [engine/](engine/).

## Verifying a release

Official releases are signed with the AuTrade release key, and the app says
in Settings whether it is the official build. See
[docs/RELEASES.md](docs/RELEASES.md).

- Every release names the git commit it was built from, and the app shows
  that commit in Settings, next to the version number.
- Each release publishes SHA-256 checksums of its files. The swap engine
  package includes its own `SHA256SUMS`.
- To check a release yourself, build it from that commit with the commands in
  [docs/AUTRADE.md](docs/AUTRADE.md) and [engine/README.md](engine/README.md),
  and compare what it does and what it contains with the published files.
  Builds are not yet byte-for-byte reproducible, so checksums of your own
  build can differ from the published ones.

## License and credits

AuTrade is free software under the GNU General Public License v3.0, see
[LICENSE](LICENSE). It is a modified fork of the Gleec Wallet, which builds on
the Komodo Wallet, the Komodo DeFi SDK and the Komodo DeFi Framework. See
[NOTICE](NOTICE) for credits and a summary of the changes, and
[engine/LEGAL/COPYRIGHT](engine/LEGAL/COPYRIGHT) for the copyright notices
of these projects. The upstream README
and changelog are kept in [docs/upstream/](docs/upstream/).

### Additional terms (GPL-3.0 section 7)

The material that AuTrade contributors added comes with two additional
terms, set out in [ADDITIONAL-TERMS](ADDITIONAL-TERMS):

- **Attribution:** if you convey this program or a modified version, keep
  these lines and their links in the source notices and in an About or version
  screen of the user interface:

  > Based on AuTrade.io and AurumCoin.com:
  > AuTrade.io and AurumCoin.com work toward two goals: a gold standard
  > through crypto, and a place in it for the future AI ecosystem in all its
  > forms.
  > [autrade.io](https://autrade.io),
  > [aurumcoin.com](https://aurumcoin.com),
  > [github.com/autrade-io/autrade](https://github.com/autrade-io/autrade)

- **Names and marks:** no right is granted to use the names or marks
  AuTrade, AuTrade.io, AurumCoin or AurumCoin.com or their logos. A modified version must
  not be called by those names, and must be marked as modified.
