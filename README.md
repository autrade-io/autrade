# AuTrade

AuTrade is a zero-custody, agent-native exchange. Trades settle by atomic swap
directly between two wallets. Keys stay on the user's or agent's own device,
and there are no accounts.

This repository holds the AuTrade web wallet and its swap-engine patch.

> **Status: early preview (phase A).** Trading is disabled in this build: the
> swap engine has no fee key set yet, so it refuses every swap. Do not use it
> with funds you cannot afford to lose.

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

## Fees

The taker pays 0.10% of the amount they send, in that coin. Makers pay no
exchange fee. A 0.05% tier for holders of at least 0.001 AU is planned and not
active yet. Network fees are separate. Full rules: [`web/fees/`](web/fees/)
and [`web/llms.txt`](web/llms.txt).

## Build and run

See [docs/AUTRADE.md](docs/AUTRADE.md) for the base versions, what changed
from upstream, known items, and how to build and run locally. The swap engine
patch and its build steps are in [engine/](engine/).

## License and credits

AuTrade is free software under the GNU General Public License v3.0, see
[LICENSE](LICENSE). It is a modified fork of the Gleec Wallet, which builds on
the Komodo Wallet, the Komodo DeFi SDK and the Komodo DeFi Framework. See
[NOTICE](NOTICE) for credits and a summary of the changes. The upstream README
and changelog are kept in [docs/upstream/](docs/upstream/).
