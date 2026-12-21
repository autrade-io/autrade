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
   - lets one AU address vouch for at most 3 taker keys per 24 hours;
   - signs `{v, kid, takerKey, auRef, eligible, issuedAt, expiresAt, sig}`,
     valid for 10 minutes. `eligible` is true at 0.001 AU or more.
   `outpoints` (`[{txid, vout}]` from the holder's own `listunspent`) is
   needed only if the node has no `scantxoutset`; the relay answers
   `NEED_OUTPOINTS`, and the same signature can be sent again with them.
4. `GET /v1/keys` serves the public key in the `/fees/relay-keys.json` format.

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
node src/server.js
```

Settings: `AUTRADE_RELAY_HOST` (default 127.0.0.1), `AUTRADE_RELAY_PORT`
(8787), `AUTRADE_RELAY_ORIGINS` (browser origins allowed, comma separated),
`AUTRADE_RELAY_RATE_PER_MIN` (30 per IP). Put it behind a TLS reverse proxy.
The key file must be mode 600; never commit it. The relay keeps no logs of
addresses.

## Needs a real AU node to confirm

The mock node uses real secp256k1 signatures but guesses AU's message prefix
and address version byte. The relay itself does not depend on them (the real
node checks signatures), but these must be checked on a real AU node:
which RPCs exist (`getblockchaininfo`, `scantxoutset`, `gettxout`,
`verifymessage`), what `chain` it reports for mainnet, and that AU wallets'
"Sign message" output verifies.
