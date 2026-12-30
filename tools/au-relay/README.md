# AuTrade AU balance relay

Checks that a taker holds AU and signs a short-lived attestation, so the
taker can get the 0.05% fee tier. Discount proof only: the relay holds no
funds and no user keys, cannot block a swap and cannot change the 0.10% fee.
If an attestation is missing or rejected, the taker pays 0.10%.

**Status:** deployed at https://relay.autrade.io (key id `relay-btc1`),
reading AuTrade's own AurumCoin node. The 0.05% tier is active: the swap
engine carries the attestation in `NegotiationDataMsg::V4` and applies it.

## Flow

1. `POST /v1/challenge` `{address, takerKey}` returns a one-time text, valid
   for 5 minutes, and a `challengeId`. The id carries the text and an
   HMAC-SHA256 of it made with a key derived from the relay key, so the relay
   keeps nothing for open challenges and no number of them can fill it:
   `AuTrade.io fee discount proof v1 | network=AU mainnet | address=… | takerKey=… | nonce=… | issuedAt=… | expiresAt=…`
2. The AU holder signs that exact text with their AU wallet ("Sign message"
   / `signmessage`, P2PKH address).
3. `POST /v1/attest` `{challengeId, signature, outpoints?}`. The relay:
   - uses each challenge once, before it expires. A challenge is used up
     only once its signature is good, and the relay keeps the used ones until
     they expire (at most 100,000; the oldest make way);
   - asks its own AU node (`verifymessage`) to check the signature;
   - checks the node is on AU mainnet;
   - counts only UTXOs of that address with at least 6 confirmations
     (mined coins at least 100), never the mempool, all from one chain tip;
   - lets one AU address link at most 3 new taker keys in any 24 hours
     (a pair that is already linked does not count again). The count is kept in a
     small SQLite file (`AUTRADE_RELAY_DB`, default `./autrade-relay.db`,
     mode 600) so it survives restarts. It holds only keyed hashes
     (HMAC-SHA256) of the address and the taker key, with a time, and rows
     older than 24 hours are deleted. The hash key is a separate file
     (`AUTRADE_RELAY_HASH_KEY_FILE`, default the database path plus
     `.hashkey`, mode 600), made on first start, so without it the database
     does not show whether a known address is in it. It uses Node's
     built-in `node:sqlite`, so no extra package;
   - signs `{v, kid, takerKey, auRef, eligible, issuedAt, expiresAt, sig}`,
     valid for 10 minutes. `eligible` is true at 0.001 AU or more;
   - links the address and the taker key when the address holds 0.001 AU
     (or will, once its newest coins have enough confirmations). The link
     is kept with no expiry, as two keyed hashes in the same SQLite file,
     until it is unlinked. The answer carries `linkToken`, a random value
     the app keeps with the link and shows to renew or unlink (only its
     keyed hash is stored). One AU address links at most 3 taker keys at
     once (`maxLinkedWalletsPerAddress`). Each linked wallet works on up to
     3 devices (browsers or installed apps) at once: every device that signs
     gets its own link token, and a fourth device's signature retires the
     oldest device's token. Unlink removes the link on every device.
     A wallet restored from its recovery phrase on another device gets its
     links back with no new AU signature: with each signature or renewal
     the app sends a restore id and a box, both derived from the recovery
     phrase (the box holds the AU address, encrypted with a key the relay
     never sees). `POST /v1/restore {takerKey, restoreId}` returns the boxes
     of that taker key's links with a matching restore id, each with a new
     device token; the app opens the box and renews as usual, which checks
     the balance. The taker key alone is public and is not enough. The
     3-device limit, the rate limits and unlink apply as for a signature. A new
     signed link (another wallet) replaces the
     oldest, so one 0.001 AU cannot keep a discount going for ever more
     wallets. `auRef` is HMAC-SHA256 of the address with a key derived from
     the relay key, so a maker who sees it cannot find the address by
     hashing known AU addresses.
   `outpoints` (`[{txid, vout}]` from the holder's own `listunspent`) is
   needed only if the node has no `scantxoutset`; the relay answers
   `NEED_OUTPOINTS`, and the same signature can be sent again with them.
4. `POST /v1/renew` `{address, takerKey, linkToken, outpoints?}` returns a fresh
   10-minute attestation for a linked pair with no new signature. The
   balance is checked again each time with the same rules, so the discount
   stays while the address holds 0.001 AU and stops when it does not (the
   link stays, so it works again when the AU is back). An unknown pair, or
   a wrong `linkToken`, gets `NOT_LINKED`. A link made before link tokens
   existed renews once without one and gets a `linkToken` in the answer. The attestation is bound to the taker key, so it helps
   nobody else.
5. `POST /v1/unlink` `{address, takerKey, linkToken}` removes the link.
   Without the right `linkToken` it answers `{unlinked: false}`, so nobody
   else can remove it. It does not free a slot in the 24-hour limit.
6. `POST /v1/balance` `{address, outpoints?}` returns the address's AU for a
   wallet screen: `confirmed_au` (6 confirmations, mined coins 100),
   `waiting_au` (confirmed but too new), `meets_minimum`, `minimum_au` and
   `check`. Read only: no signature, no attestation, no link. Same cache as
   `renew`, and a tighter limit of its own: 4 a minute per IP.
7. `GET /v1/keys` serves the public key in the `/fees/relay-keys.json` format.

## Two kinds of AurumCoin wallet sign differently

The AurumCoin 0.12 wallets put `Aurumcoin Signed Message:\n` in front of a
signed message, and the v32 wallets (Bitcoin Core based, current
`master` of github.com/aurumcoin-au/Aurumcoin-AU) put
`Bitcoin Signed Message:\n`. A node's `verifymessage` accepts only its own,
so a signature from the other kind of wallet would fail. The relay checks
the signature itself first (`src/message-sig.js`, both prefixes, AU P2PKH
version 0) and asks its node only when that check says no. Tested with the
v32 wallet's own vectors from `src/test/util_tests.cpp`. The AuTrade wallet's
own AU address signs with the v32 prefix.

## Protection before a public server

- **Limits.** Per IP (IPv6 counted per /64): 30 requests a minute, 10 a
  minute for the calls that can reach the AU node (`attest`, `renew`,
  `balance`), of which `balance` may use 4, and 10 new challenges a minute.
  Per AU address, from all callers together, 12 a minute of each kind, and
  each kind counts only once the request shows it may: `attest` once its
  signature is good, `renew` and `unlink` only with the link's token
  (counted per link), and the read-only `balance` on its own. Challenges are
  not counted per address. So someone without the AU key or the link token
  cannot use up the limits the holder relies on. For everyone together: at
  most 4 node checks at once (50 may wait) and 120 a minute, with a separate
  120 a minute kept for renewals of linked wallets, so requests anyone can
  send cannot block those; beyond that the answer is `BUSY`. The node runs one `scantxoutset` at a
  time and refuses a second, so the relay queues scans one by one; a full
  scan checks the 100 largest outputs of the address, so many tiny
  outputs sent to it cannot hide the real coins. So rotating IP addresses or AU
  addresses cannot overload the node. All of this is in memory, with a
  one-minute rolling window, under salted hashes that change on every start.
  Nothing about a discount or an attestation depends on the IP address.
- **Cache.** A good balance result is reused for 300 seconds, and requests
  for the same address that arrive while the node is still answering share
  that one check, so a burst on one address reaches the node once. A failed
  check is not kept. (A discount may outlast a move of the AU by a few
  minutes; the cache leans toward protecting the node.)
- **Read-only node access.** The RPC client refuses every method except
  `getblockchaininfo`, `getinfo`, `getbestblockhash`, `getblockhash`,
  `getblockheader`, `gettxout`, `scantxoutset`, `verifymessage`,
  `listunspent` and `help`, before anything is sent, and it refuses a node
  that is not on this machine unless TLS is used. On the server the AU
  node's RPC must listen only on 127.0.0.1 (`rpcbind=127.0.0.1`,
  `rpcallowip=127.0.0.1`), its port must stay closed in the firewall, and
  the relay is the only thing in front of it.
- **Answers.** A good answer has `result` (`eligible`, `not_eligible` or
  `waiting_for_confirmations`) and `check`: `block_height`,
  `confirmations` (`required` 6, `required_mined` 100, `lowest_counted`),
  `source_mode` (`full_scan`: the node listed the address's coins itself;
  `holder_outpoints`: the holder named the coins and the node checked each
  one), `cached` and `checked_at`. Only `eligible` with a valid
  attestation gives 0.05%.
- **Errors.** Every error has `error`, `kind`, `retryable` and
  `fallback: "standard_fee"`, and never an attestation:
  - `service_unavailable` (HTTP 503, `Retry-After`): the relay or its node
    could not answer (`NODE_UNAVAILABLE`, `BUSY`, `CHAIN_TIP_CHANGED_TRY_AGAIN`, ...).
    A challenge whose signature was already good can be sent again.
  - `rate_limited` (429): too many requests.
  - `verification_failed` (400 or 404): the proof itself is not good
    (`INVALID_SIGNATURE`, `CHALLENGE_EXPIRED`, `UNKNOWN_OR_USED_CHALLENGE`, `NOT_LINKED`).
  - `needs_outpoints`, `bad_request`.
  In every one of these cases, and when the relay does not answer at all,
  the taker pays the standard 0.10% and the swap goes on. A maker or engine
  that gets an attestation that fails `verifyAttestation()` (wrong taker
  key, expired, unknown `kid`, bad signature) treats it the same way: no
  discount, never "verified".
- **Logs.** The relay writes no request log. The local test start prints one
  line per request with no IP and no AU address. The only file is the
  daily-limit database, which holds keyed hashes and deletes vouch rows
  after 24 hours, next to its hash key file.

## Upgrading an older database

A database made before keyed hashes holds plain sha256 hashes. On the first
start with this version its rows are marked as old (`keyed = 0`) and still
work: an old vouch counts until it leaves the 24-hour window, and an old
link is rewritten with the keyed hash the first time it is used. The relay
prints how many old rows are left at start. `dropLegacyLinks()` in
`src/vouch-store.js` deletes old links that were never used again; those
owners then sign once more.

## Signature

ES256K: secp256k1 ECDSA over SHA-256 of `"AUTRADE_ATTESTATION_V1\n"` plus the
JSON of `v, kid, takerKey, auRef, eligible, issuedAt, expiresAt` in that
order, no spaces. `sig` is the 64-byte compact r||s, low S, hex.
`verifyAttestation()` in `src/attestation.js` is what a maker or engine runs:
it accepts an attestation only for its own `takerKey`, before `expiresAt`,
with a lifetime of at most 15 minutes, signed by a listed `kid`.

## Run

```sh
npm ci
npm test                                   # all tests, mock AU node, no network
node scripts/keygen.js relay-1 /etc/autrade/relay-key.json   # on the relay machine
AUTRADE_RELAY_KEY_FILE=/etc/autrade/relay-key.json \
AU_RPC_PORT=<AU node RPC port> AU_RPC_USER=… AU_RPC_PASS=… \
node --disable-warning=ExperimentalWarning src/server.js
```

Settings: `AUTRADE_RELAY_HOST` (default 127.0.0.1), `AUTRADE_RELAY_PORT`
(8787), `AUTRADE_RELAY_ORIGINS` (browser origins allowed, comma separated),
`AUTRADE_RELAY_RATE_PER_MIN` (30 per IP), `AUTRADE_RELAY_DB` (the SQLite
file above), `AUTRADE_RELAY_HASH_KEY_FILE` (the hash key file above; keep
it with the database's backups, but never in the same public place),
`AUTRADE_RELAY_TRUST_PROXY` (`1` when a reverse proxy on the
same machine sets `X-Real-IP`: only requests from 127.0.0.1 or ::1 are then
counted by that header). Put it behind a TLS reverse proxy.
The key file must be mode 600; never commit it. The relay keeps no logs of
addresses.

## Try it with a local preview

To test the app's AU discount screen (Settings > AU fee discount) against
your own AurumCoin wallet, run the relay on the same computer:

- Windows: double-click `start-local.cmd`. It checks for Node.js 22, on the
  first run installs the two locked dependencies with `npm ci`, and starts
  `scripts/start-local.js`.
- Other systems: `npm ci --omit=dev && node scripts/start-local.js`.

`start-local.js` reads `rpcuser`, `rpcpassword` and `rpcport` from
`aurumcoin.conf` (the `AURUMCOIN_CONF` setting,
`%APPDATA%\Aurumcoin`, `%APPDATA%\AurumCoin` or `~/.aurumcoin`) and never
prints the password. It listens on `http://127.0.0.1:8787`, accepts requests
from `http://localhost:8080`, and keeps a local test key and the daily-limit
file in `%LOCALAPPDATA%\AuTrade`. When the node has no `scantxoutset`, it
reads the address's coins with the wallet's `listunspent`, so the address
must belong to the wallet on that computer. The test key is never published
and no swap trusts it.

## Checking against a real AU node

The mock node uses real secp256k1 signatures but guesses AU's message prefix
and address version byte. The relay itself does not depend on them, because
the real node checks signatures with `verifymessage`, as the earlier AuTrade
verifier did. What still has to be seen on a real node: which commands it has
(`getblockchaininfo`, `scantxoutset`, `gettxout`, `verifymessage`), what
`chain` it reports, and that a signature from an AU wallet verifies.

`scripts/real-node-check.js` does this on the machine that runs the AU
wallet, read-only. It reads `rpcuser`, `rpcpassword` and `rpcport` from
`aurumcoin.conf` (`--conf <path>`), lists which commands the node has, and
with `--address <AU address>` runs one full proof: it prints the text to sign,
takes the signature pasted from the wallet's "Sign message", and prints
whether the address is eligible and whether the attestation verifies. It
never prints the address and never asks for a private key or seed words. If
the node has no `scantxoutset`, it reads the address's coins with the local
wallet's `listunspent`, as a holder's own wallet would.
