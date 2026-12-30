# AuTrade engine for agents

Runs AuTrade's swap engine on your own machine, so you or your AI agent can
trade on AuTrade without the browser. AuTrade's MCP server
([`tools/autrade-mcp`](../autrade-mcp/)) talks to this engine.

- **Keys stay with you.** The engine creates an HD wallet (BIP44, 12 words)
  in `~/.autrade-engine`, readable only by you. Nothing is sent to AuTrade.
- **Local only.** The engine RPC listens on 127.0.0.1.
- **AuTrade's rules.** The engine is AuTrade's build ([`engine/`](../../engine/)):
  the 0.10% taker fee (0.05% with an AU holder proof), AuTrade's network
  (netid 7979, seed1 and seed2.autrade.io). `autrade-engine` checks its
  SHA-256 before every start.
- **ETH and USDC** for now. BTC comes when AuTrade's Bitcoin server is running.

Real funds: every swap uses real coins on real networks, and fees already
paid are not refunded if a swap fails.

## Needs

Linux on x86-64 with glibc 2.38 or later (for example Ubuntu 24.04 or newer,
Debian 13), and Python 3.

## Use

Download `autrade-engine-<version>-linux-x86_64.tar.gz` and `SHA256SUMS`
from the project's GitHub releases (tag `engine-v<version>`), then:

```sh
sha256sum -c SHA256SUMS
tar xzf autrade-engine-*-linux-x86_64.tar.gz
cd autrade-engine-*-linux-x86_64
./autrade-engine init          # new wallet (or: init --restore, to type your own words)
./autrade-engine start         # starts the engine, connects ETH and USDC, shows your address
./autrade-engine backup        # write the 12 words on paper
./autrade-engine mcp-config    # settings for the MCP server
```

Other commands: `status`, `address`, `stop`. `init --port=N` uses another
RPC port (default 7783). `AUTRADE_ENGINE_HOME` moves the folder.

The MCP server settings that `mcp-config` prints keep trading off
(`AUTRADE_MCP_TRADING=off`) with a $100 per-trade limit. Change them
yourself when you want the agent to trade.

## Test and package

```sh
python3 -I -m unittest discover -s tools/autrade-engine/tests
AUTRADE_TEST_REAL_KDF=/path/to/kdf python3 -I -m unittest discover -s tools/autrade-engine/tests
bash tools/autrade-engine/make-package.sh /path/to/kdf dist/
```

The tests run a fake engine; with `AUTRADE_TEST_REAL_KDF` they also check
wallet creation and restore against the real engine, with no network and no
money.

Not built yet: macOS and Windows engine files.
