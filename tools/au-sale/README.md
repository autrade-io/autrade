# AuTrade one-time AU sale

Sells **0.001 AU for 0.001 BTC, once per user**, so someone with no AU can
get the 0.05% fee tier. It is a small separate service, not part of the
exchange: the exchange never holds funds, and AU is not a trading pair.

**Status:** built and tested locally with mocks and a test network. The
project owner has approved the sale; it is not deployed yet and stays off
until launch (it also needs AuTrade's own Bitcoin Electrum server).
**Closed by default:** it takes no order unless `AUTRADE_SALE_OPEN=true`,
and it sends no AU unless `AUTRADE_SALE_SEND=live`.

## How it works

1. `POST /v1/orders {auAddress}`: the user names an AU P2PKH address
   (starts with `1`). They get a new BTC address of ours, the amount
   (0.00100000 BTC), a `bitcoin:` link and an expiry (60 minutes).
   Asking again for the same AU address returns the same order.
2. The service checks each open order's BTC address every 30 seconds through
   our own Electrum server (Fulcrum on the VPS).
3. Once 0.001 BTC to that address has **2 confirmations**, it sends 0.001 AU
   from a small hot wallet (`sendtoaddress`), and records the AU txid.
4. `GET /v1/orders/<id>` shows the state: `awaiting_payment`,
   `payment_seen`, `paid`, `sending`, `delivered`, `expired` or
   `needs_review` (with a reason).

The buyer carries the timing risk: AU goes out only after the BTC payment is
confirmed. No atomic swap is needed, so this works while AU has no active
CLTV/CSV.

## Rules and limits

- **Once per AU address**, and at most 50 deliveries a day. (A rule of once
  per paying BTC address was removed on Dec 24: buyers who pay from an
  exchange share its sending addresses and were held for review, while
  anyone could pass it with a new BTC address. The paying addresses are
  still kept for the books.)
- **No automatic refunds.** Underpaid (`UNDERPAID`), paid after the order
  expired plus 30 minutes (`LATE_PAYMENT`, also when it comes after the
  order already shows `expired`: expired orders are watched for a week),
  still unconfirmed after a day
  (`UNCONFIRMED_TOO_LONG`): all wait for a person. Overpaid: AU is sent, with `OVERPAID_NOTE`.
  The server has no BTC private key (watch-only `zpub`), so it cannot refund
  by itself even by mistake.
- **Never sends twice.** An order is marked `sending` before the send call.
  If the call errors or times out, or the service stops in the middle, the
  order goes to `needs_review` (`SEND_UNCERTAIN` / `SEND_ERROR_CHECK_WALLET`)
  and is never retried by itself. `npm run review` lists these and looks in
  the hot wallet for a send with the order's comment (`autrade-sale <id>`).
- **Caps:** 50 deliveries a day, 200 open orders, 5 new orders per IP per
  hour (IPv6 per /64), 60 requests per IP per minute.
- **Stock:** before each send the hot wallet must hold 0.001 AU plus a 0.0005
  AU fee reserve, on AU mainnet; otherwise the order stays `paid` and is
  sent once stock is back.
- **Data kept** (SQLite, mode 600): orders with the AU address, our BTC
  address, payment txids, paying addresses, AU txid and times. No IP address
  is stored. `npm run export` writes the records as CSV for the books.
- **Deleted after 7 years:** once a day the service deletes finished orders
  (delivered or expired) whose last change is more than 7 years old
  (7 x 365.25 days). Orders that are open or wait for a person are kept.
  The BTC address counter is kept, so a deposit address is never reused.
  After the delete, that AU address could use the offer again.

## Settings (environment)

| Variable | Meaning |
| --- | --- |
| `AUTRADE_SALE_OPEN` | `true` to take orders (default closed) |
| `AUTRADE_SALE_SEND` | `off` (default), `dry_run`, or `live` |
| `AUTRADE_SALE_XPUB` | account **zpub** (BIP84) of a BTC wallet that only the project owner holds; `vpub` for testnet |
| `AUTRADE_SALE_BTC_NETWORK` | `main` (default), `test`, `regtest` |
| `AUTRADE_SALE_ELECTRUM_HOST` / `_PORT` / `_TLS` | our Electrum server |
| `AUTRADE_SALE_AU_HOST` / `_PORT` / `_USER` / `_PASS` / `_WALLET` | the AU hot wallet node (RPC on 127.0.0.1 only) |
| `AUTRADE_SALE_DB` | SQLite file (default `./autrade-sale.db`) |
| `AUTRADE_SALE_ORIGINS` | allowed browser origins, comma separated |
| `AUTRADE_SALE_PORT` / `_BIND` | default `8788` on `127.0.0.1` |
| `AUTRADE_SALE_TRUST_PROXY` | `1` when nginx on the same machine forwards to the sale: requests from 127.0.0.1 are then counted by the `X-Real-IP` header, so each customer has their own limits (5 new orders an hour, 60 requests a minute) |

Hot wallet notes: a separate AurumCoin node wallet (for example `sale`)
holding only a small stock of AU; `addresstype=legacy` and
`changetype=legacy`, because segwit is not active on AU mainnet. The AU RPC
client allows only `getblockchaininfo`, `getbalances`, `getbalance`,
`getwalletinfo`, `validateaddress`, `sendtoaddress`, `gettransaction` and
`listtransactions`.

BTC wallet notes: each order uses the next receiving address of the zpub
and never reuses one. When you open the same account in a wallet such as
Sparrow or Electrum, raise its gap limit above the number of orders, so it
finds every payment.

## Local demo and tests

```sh
npm ci
npm test          # 19 tests, mocks only
npm run demo      # test network, dry run, port 8788; POST /demo/pay {"orderId":"…"} pretends to pay
```

Node 22 or newer (uses the built-in `node:sqlite`).
