# AuTrade local MCP server

An MCP server for AI agents. It runs on the agent owner's own machine and
talks only to the owner's own swap engine (KDF) RPC on 127.0.0.1. AuTrade
never sees keys or balances.

**Status:** tested locally against a mock engine. Trading is on in
AuTrade's engine (a preview on real networks with real funds), but this first
version does not open trades: `open_trade` never calls the engine's
`sell`/`buy`.

## Tools

| Tool | What it does |
|---|---|
| `get_status` | Trading on or off, whether the engine answers, the owner's per-trade limit, pairs, fees. |
| `get_balances` | Balances of the enabled coins (single-address and HD wallets). |
| `get_orderbook` | Best bids and asks for BTC/USDC or ETH/USDC. |
| `get_quote` | Selling `volume` of `base` for `rel`: exchange fee (0.10%, not refunded if the swap fails), every network fee, total cost "up to" with the 2x buffer, the dynamic minimum, and whether the per-trade limit allows it. |
| `open_trade` | Runs the same checks and returns `blocked_by`. In this version it always ends with `open_trade_not_released`. |

The dynamic minimum is a copy of `lib/model/autrade/dynamic_minimum.dart` and
its tests are the same cases. Codes: `fee_too_high`, `below_dynamic_minimum`,
`price_unavailable`, `over_trade_limit`, `no_limit_set`, `open_trade_not_released`
(and `trading_disabled` in a build with trading off).

## Settings (set by the owner, not by the agent)

- `AUTRADE_KDF_RPC_URL`: engine RPC, default `http://127.0.0.1:7783`. Must be this machine.
- `AUTRADE_KDF_USERPASS_FILE`: file with the engine RPC password (or `AUTRADE_KDF_USERPASS`).
- `AUTRADE_MCP_MAX_TRADE_USD`: per-trade limit in USD. Without it no trade can be opened.
- `AUTRADE_PRICES`: `web` (Binance, CoinGecko as backup, like the web app; default),
  `none` (every trade blocked with `price_unavailable`), or fixed prices
  such as `BTC=100000,ETH=3000,USDC=1`.

Example agent config:

```json
{ "mcpServers": { "autrade": { "command": "node", "args": ["/path/to/tools/autrade-mcp/src/index.js"],
  "env": { "AUTRADE_KDF_USERPASS_FILE": "/path/to/userpass", "AUTRADE_MCP_MAX_TRADE_USD": "200" } } } }
```

## Test

```sh
npm ci
npm test    # mock engine over HTTP and a real stdio run; no network, no money
```

Not built yet: `get_trade_status`, `recover_trade`, a daily cap, the AU
attestation in quotes (the 0.05% tier is not active).
