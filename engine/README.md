# AuTrade swap engine

The browser app runs the Komodo DeFi Framework (KDF) swap engine compiled to
WebAssembly. AuTrade uses its own build of the engine, made from upstream
commit `d56a7bc5028f10b9c1bb8370bb2ee16444796a23` plus `autrade-kdf.patch`.

## What the patch changes

- **Fee rate.** The taker pays 0.10% of the amount they send, for every pair
  (upstream: 2%, or 1% when GLEEC is in the pair). Makers pay nothing.
- **AU-holder rate (0.05%).** New module `mm2_main/src/lp_swap/au_discount.rs`.
  The app gives the engine the balance relay's attestation with the RPC
  `autrade_set_au_attestation` (`{"attestation": {...}}`, or `null` to remove
  it); `autrade_au_discount_status` reports whether a new swap would pay
  0.05%. The engine checks the attestation itself: relay key by `kid`
  (`RELAY_KEYS`, kept in sync with `web/fees/relay-keys.json`), ES256K
  signature over the relay's canonical bytes, lifetime of at most 900
  seconds, not expired, `eligible`, and issued for the wallet's own key. As a
  taker, the engine sends it in the negotiation reply as a new message
  version, `NegotiationDataMsg::V4` (V3 plus the attestation), when it stays
  valid for 180 more seconds. The maker's engine checks it for the key that
  signs the taker's swap messages; if it fails, the maker ends the
  negotiation before any fee is paid. Both sides store the decision in their
  `Negotiated` event (`au_discount`), so a restarted swap keeps the rate, and
  both compute the fee with `DexFee::new_for_swap`. Without an attestation
  the taker sends V3 as before and pays 0.10%. A maker on an older engine
  cannot read V4, so that swap does not start and nothing is paid. After a
  maker refuses the attestation, or does not answer a negotiation that
  carried it, the taker leaves the attestation out with that maker for an
  hour (`au_refused_by`), so the next swap with it goes at 0.10% instead of
  failing again. Swaps on
  the newer state-machine protocol (`use_trading_proto_v2`, off in AuTrade)
  stay at 0.10%. Fee estimates before a swap (`trade_preimage`) show 0.05%
  when the engine holds a usable attestation; `max_taker_vol` and the
  balance check at swap start still allow for 0.10%.
- **Fee key.** The fee goes to one compressed secp256k1 public key, set at
  build time with `AUTRADE_DEX_FEE_PUBKEY`. Each coin derives its own address
  from that key. BTC and other UTXO coins: a P2PKH output to the key's
  hash160, which on BTC is the legacy address starting with 1, also when the
  coin itself runs in SegWit mode (`generate_taker_fee_tx_outputs` and
  `validate_fee` use `Builder::build_p2pkh`). ETH and ERC-20 tokens such as
  USDC: one 0x address, keccak-256 of the uncompressed key.
- **No burn.** The burn key equals the fee key, so no part of the fee is split.
- **No built-in price services.** Upstream asked Gleec- and Komodo-run price
  hosts during every swap and for the market maker bot. The list is empty, so
  the engine contacts no such host; swaps do not need these prices.
- **Calm Electrum retries.** When no Electrum server for a coin can be
  reached, the engine waits until the first server's suspension ends (at most
  a minute, doubling per failure) instead of retrying every second. A missing
  server no longer floods the log.
- **Bot cost floor.** An optional market maker setting,
  `min_profit_over_cost` (AuTrade's bot uses 1.02), keeps every offer at or
  above the bot's average buy price of the coin it sells times that factor,
  so the bot holds a coin rather than sell it at a loss. Without the setting
  the bot behaves as upstream. Only the native engine runs the bot, so the
  web (wasm) engine is unchanged by it.
- **Placeholder guard.** Without `AUTRADE_DEX_FEE_PUBKEY` the build uses the
  BIP-341 "nothing up my sleeve" point, whose private key nobody knows, and
  refuses `buy`, `sell`, `setprice` and swap start. Quotes still work, so the
  app can show prices and fees.

## Helper functions in `au_discount.rs`

The patch is kept exactly as the published engine was built from it, so
these short notes live here instead of in the patch:

- `is_lower_hex`: true when a string is lowercase hex of the given length.
- `is_safe_kid`: true when a key id is 1 to 64 letters, digits, `-`, `_` or `.`.
- `x_coordinate`: the 32-byte x coordinate of a 33-byte compressed key.
- `refusal_active`: true while a maker's refusal is less than an hour old.
- `maker_refused_recently`: true when this maker refused the attestation in
  the last hour, so the taker leaves it out.
- `stored_attestation`: the attestation the app gave the engine, if any.
- `my_mm2_pubkey`: the wallet key that swap messages are signed with.
- `status_of`: whether the held attestation gives 0.05% now, and if not, why.
- `au_discount_status_rpc`: the `autrade_au_discount_status` RPC.

## Build

Requires Rust 1.94.0 with the `wasm32-unknown-unknown` target, wasm-pack and
`protoc` (the protobuf compiler).

```sh
git clone https://github.com/GLEECBTC/komodo-defi-framework.git kdf
cd kdf
git checkout d56a7bc5028f10b9c1bb8370bb2ee16444796a23
git apply ../engine/autrade-kdf.patch
# Leave AUTRADE_DEX_FEE_PUBKEY unset for a preview build (trading disabled).
AUTRADE_DEX_FEE_PUBKEY=<compressed public key, 66 hex characters> \
RUSTUP_TOOLCHAIN=1.94.0 \
wasm-pack build --release mm2src/mm2_bin_lib --target web \
  --out-dir ../../target/target-wasm-release
```

If wasm-pack's own `wasm-opt` step stops on the sign-extension feature, run
it by hand:

```sh
wasm-opt target/target-wasm-release/kdflib_bg.wasm \
  -o target/target-wasm-release/kdflib_bg.wasm -O \
  --enable-bulk-memory --enable-nontrapping-float-to-int \
  --enable-sign-ext --enable-mutable-globals
```

If wasm-pack cannot download its own `wasm-opt`, build with `--no-opt` and run
a local binaryen instead:

```sh
wasm-opt -O --enable-bulk-memory --enable-nontrapping-float-to-int \
  --enable-sign-ext --enable-mutable-globals --enable-reference-types \
  --enable-multivalue target/target-wasm-release/kdflib_bg.wasm \
  -o target/target-wasm-release/kdflib_bg.wasm
```

Copy the contents of `target/target-wasm-release` to
`sdk/packages/komodo_defi_framework/web/kdf/bin/`.

## Network

Makers check that the taker paid their own fee rate to their own fee key, so
AuTrade's engine cannot trade with makers on the Komodo/Gleec networks, and
AuTrade does not connect to them at all. The seed nodes in
`sdk/packages/komodo_defi_framework/assets/config/seed_nodes.json` are
AuTrade's own (`seed1.autrade.io`, `seed2.autrade.io`) on AuTrade's own
netid, 7979 (`kDefaultNetId` in
`sdk/packages/komodo_defi_types/lib/src/constants.dart`). The engine derives
the ports from the netid: P2P tcp 39692, wss 39702. Until the seed nodes run,
the order book is empty.

## License

The engine is licensed under the GNU General Public License v3.0 (see
`LICENSE` at the root of this repository). The copyright notices and the
third-party licenses are in `LEGAL/` and are also shown on the app's licenses
screen.

The swap engine is based on the Komodo DeFi Framework, originally developed
by The SuperNET Developers and published under the GNU General Public License
(GPL-2.0 until June 2022). Its later versions came with an additional license
notice that adds restrictions to the GNU General Public License. As permitted
by section 7 of the GNU General Public License v3.0, AuTrade removes those
additional restrictions and does not include that notice. Every copyright
notice is kept, in the source files and in engine/LEGAL/COPYRIGHT.
