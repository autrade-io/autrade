# AuTrade server setup

The scripts that set up and run AuTrade's own servers, published so anyone
can check what those servers do. They hold no keys, passwords or server
addresses: every secret is made on the server during setup and stays there.

| Folder | What it sets up |
| --- | --- |
| `btc1/` | The Bitcoin server: Bitcoin Core and Fulcrum (Electrum), the AurumCoin node, the AU explorer, the AU discount relay (`tools/au-relay`) behind nginx, a backup tool and a status tool. Settings are in `btc1-settings.conf`. |
| `btc1/explorer/` | The AU explorer (eIquidus): its look (hidden pages, boxes, footer, images), a patch, and the API page settings. |
| `bot/` | The project's ETH/USDC market-maker bot: the engine settings, the price source, the guard that checks funds and alerts, and its tests. The bot is installed with quoting off. |
| `seed/` | A peer-to-peer seed node for the trading network (`seed1`, `seed2`). |

The bug report service is in `tools/au-report-worker`.

The swap engine binary (`kdf`) is not stored here. Build it from the
engine patch in `engine/` and compare its SHA256 with the one each setup
script checks.

Logs: the relay's and the explorer's nginx fronts write no access log, and
requests that hit a rate limit are not written to the error log. Logs that
hold IP addresses are kept at most 30 days (system log) or 4 weeks (text
logs). The AU sale keeps its sale records for 7 years.

Layout: on the server the setup script expects `explorer-img/`,
`explorer-update/`, `explorer-update-1225/` and `explorer-api-1225/` next to
it. Here their files are in `btc1/explorer/` and `btc1/explorer/img/`.

Run the bot tests with `python3 -I test_guard.py` and `python3 -I test_prices.py`
inside `bot/`.
