# AuTrade AU balance relay

Checks that a taker holds AU and signs a short-lived attestation, so the
taker can get the 0.05% fee tier. Discount proof only: the relay holds no
funds and no user keys, cannot block a swap and cannot change the 0.10% fee.
If an attestation is missing or rejected, the taker pays 0.10%.

**Status:** tested locally against a mock AU node. Not deployed. The 0.05%
tier is not active yet (it also needs the planned `NegotiationDataMsg::V4`).

## Flow

1. `POST /v1/challenge` `{address, takerKey}` returns a one-time text, valid
   for 5 minutes:
   `AuTrade.io fee discount proof v1 | network=AU mainnet | address=… | takerKey=… | nonce=… | issuedAt=… | expiresAt=…`
2. The AU holder signs that exact text with their AU wallet ("Sign message"
   / `signmessage`, P2PKH address).
3. `POST /v1/attest` `{challengeId, signature, outpoints?}`. The relay:
   - uses each challenge once, before it expires;
   - asks its own AU node (`verifymessage`) to check the signature;
   - checks the node is on AU mainnet;
   - counts only UTXOs of that address with at least 6 confirmations
     (mined coins at least 100), never the mempool, all from one chain tip;
   - lets one AU address link at most 3 new taker keys in any 24 hours
     (a pair that is already linked does not count again). The count is kept in a
     small SQLite file (`AUTRADE_RELAY_DB`, default `./autrade-relay.db`,
     mode 600) so it survives restarts. It holds only sha256 hashes of the
     address and the taker key, with a time, and rows older than 24 hours
     are deleted (a hash does not hide an address someone already knows, so
     the 24-hour deletion is what limits what the file can tell). It uses
     Node's built-in `node:sqlite`, so no extra package;
   - signs `{v, kid, takerKey, auRef, eligible, issuedAt, expiresAt, sig}`,
     valid for 10 minutes. `eligible` is true at 0.001 AU or more;
   - links the address and the taker key when the address holds 0.001 AU
     (or will, once its newest coins have enough confirmations). The link
     is kept with no expiry, as two sha256 hashes in the same SQLite file,
     until it is unlinked.
   `outpoints` (`[{txid, vout}]` from the holder's own `listunspent`) is
   needed only if the node has no `scantxoutset`; the relay answers
   `NEED_OUTPOINTS`, and the same signature can be sent again with them.
4. `POST /v1/renew` `{address, takerKey, outpoints?}` returns a fresh
   10-minute attestation for a linked pair with no new signature. The
   balance is checked again each time with the same rules, so the discount
   stays while the address holds 0.001 AU and stops when it does not (the
   link stays, so it works again when the AU is back). An unknown pair gets
   `NOT_LINKED`. The attestation is bound to the taker key, so it helps
   nobody else.
5. `POST /v1/unlink` `{address, takerKey}` removes the link. Only someone
   who knows which AU address belongs to which taker key can call it; the
   worst a stranger who knew both could do is make the owner sign once
   more. It does not free a slot in the 24-hour limit.
6. `GET /v1/keys` serves the public key in the `/fees/relay-keys.json` format.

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
file above). Put it behind a TLS reverse proxy.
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
