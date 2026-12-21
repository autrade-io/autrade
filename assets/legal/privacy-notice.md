AuTrade is designed to collect as little data as possible.

## What stays on your device

- Your seed phrase and private keys, encrypted with your password.
- Your wallet settings, address book and trade history.

None of this is sent to the AuTrade project or anyone else.

## What AuTrade does not do

- No user accounts, sign-up or KYC.
- No analytics, tracking or advertising.
- No geo-blocking service that reads your location or IP address.

## What leaves your device

To work, the app has to talk to public networks:

- **Blockchain nodes** receive your public addresses to read balances and
  to broadcast the transactions you approve. For ETH and USDC these are
  public nodes run by others: ethereum-rpc.publicnode.com, eth.drpc.org,
  1rpc.io and eth.llamarpc.com. For BTC they will be AuTrade's own servers.
- **The peer-to-peer trading network** receives your public orders and the
  data needed to complete a swap with another trader.
- **Public price sources** receive requests for market prices.
- **Block explorers** (etherscan.io for ETH and USDC, blockchair.com for
  BTC) receive your address or a transaction ID only when you open a link
  to them. AuTrade does not list past ETH and USDC transactions itself yet,
  so it sends your address to no history service.

Like any internet service, these third parties can see your IP address. You
can use a VPN or Tor if you want to hide it.

## Contact

Questions about privacy can be raised through the AuTrade website,
https://autrade.io.
