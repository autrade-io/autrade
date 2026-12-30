# AuTrade local MCP server

An MCP server for AI agents. It runs on the agent owner's own machine and
talks only to the owner's own swap engine (KDF) RPC on 127.0.0.1. AuTrade
never sees keys or balances.

**Status:** version 0.2.0, tested locally against a mock engine. Trading is
on in AuTrade's engine (real networks, real funds). `open_trade` takes an
offer only when the owner has turned trading on (`AUTRADE_MCP_TRADING=on`)
and the trade passes the owner's per-trade limit, a USD price check and the
dynamic minimum. It sells as FillOrKill: the order matches an offer now or is
cancelled, and never stays on the book.

**What you need:** your own AuTrade swap engine running on the same machine
(a native build of [`engine/`](../../engine/), which carries AuTrade's fee
rules and joins AuTrade's network, netid 7979).
[`tools/autrade-engine`](../autrade-engine/) sets it up and runs it, with an
HD wallet that stays on your machine (Linux x86-64 for now).

## Tools

| Tool | What it does |
|---|---|
| `get_status` | Trading on or off, whether the engine answers, the owner's per-trade limit, pairs, fees. |
| `get_balances` | Balances of the enabled coins (single-address and HD wallets). |
| `get_orderbook` | Best bids and asks for BTC/USDC or ETH/USDC. |
| `get_quote` | Selling `volume` of `base` for `rel`: exchange fee as the engine computes it (0.10%, or 0.05% when the engine holds a valid AU attestation; not refunded if the swap fails), every network fee, total cost "up to" with the 2x buffer, the dynamic minimum, and whether the per-trade limit allows it. |
| `open_trade` | Runs the same checks. If none blocks the trade, sends one FillOrKill `sell` at the quoted price and returns its `uuid`; otherwise returns `blocked_by`. Real funds. |
| `get_trade_status` | Where a swap stands (`running`, `finished` or `failed`), with its coins, amounts and events. |

The dynamic minimum is a copy of `lib/model/autrade/dynamic_minimum.dart` and
its tests are the same cases. Codes: `fee_too_high`, `below_dynamic_minimum`,
`price_unavailable`, `over_trade_limit`, `no_limit_set`, `trading_off_by_owner`
(and `trading_disabled` in a build with trading off). Engine errors:
`EngineUnreachable`, `EngineNotConfigured`, `engine_refused_quote`,
`engine_refused_trade`.

## Settings (set by the owner, not by the agent)

- `AUTRADE_KDF_RPC_URL`: engine RPC, default `http://127.0.0.1:7783`. Must be this machine.
- `AUTRADE_KDF_USERPASS_FILE`: file with the engine RPC password (or `AUTRADE_KDF_USERPASS`).
  Without it the server still starts and lists its tools, and every engine
  call answers `EngineNotConfigured`.
- `AUTRADE_MCP_MAX_TRADE_USD`: per-trade limit in USD. Without it no trade can be opened.
- `AUTRADE_MCP_TRADING`: `on` lets `open_trade` take offers with real funds.
  Anything else, or unset, keeps it off: the agent sees quotes and what would
  block a trade, and nothing is sold.
- `AUTRADE_PRICES`: `web` (Binance, CoinGecko as backup, like the web app; default),
  `none` (every trade blocked with `price_unavailable`), or fixed prices
  such as `BTC=100000,ETH=3000,USDC=1`.

Example agent config:

```json
{ "mcpServers": { "autrade": { "command": "node", "args": ["/path/to/tools/autrade-mcp/src/index.js"],
  "env": { "AUTRADE_KDF_USERPASS_FILE": "/path/to/userpass", "AUTRADE_MCP_MAX_TRADE_USD": "200" } } } }
```

## Install as an MCP bundle

Each release has `autrade-mcp-<version>.mcpb` on the project's GitHub
releases page (tag `mcp-v<version>`), with its SHA-256 in `SHA256SUMS`. Apps
that read MCP bundles ask for the five settings above when you install it.
The bundle carries its own packages and needs Node.js 22 or later.

The same release is listed in the MCP Registry as `io.autrade/mcp`
([`server.json`](server.json)).

## Test and build

```sh
npm ci
npm test             # mock engine over HTTP and a real stdio run; no network, no money
npm run build:mcpb   # dist/autrade-mcp-<version>.mcpb, dist/server.json, dist/SHA256SUMS
```

`build:mcpb` checks that `package.json`, `manifest.json` and `server.json`
agree, installs only the runtime packages from `package-lock.json`, packs the
bundle with the MCPB tool (`@anthropic-ai/mcpb` 2.1.2, or `MCPB_CLI`), writes
the bundle's SHA-256 into `dist/server.json`, and starts the bundle to check
that it lists its six tools. It publishes nothing.

Not built yet: a daily cap, `recover_trade` (a failed swap refunds by itself
after its time-lock), buying with `rel` as the amount, and setting the AU
attestation from the server (the engine applies 0.05% only when the
owner has given it a valid attestation).
