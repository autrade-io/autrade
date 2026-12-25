**Updated:** December 25, 2026

AuTrade is designed to collect as little data as possible.

## What stays on your device

- Your seed phrase and private keys, encrypted with your password.
- Your wallet settings, address book and trade history.

None of this is sent to the AuTrade project or anyone else. Settings are kept in your browser's storage or in the app's files on your device. AuTrade sets no cookies and does no tracking.

## What AuTrade does not do

- No user accounts, sign-up or KYC.
- No analytics, tracking or advertising.
- No geo-blocking service that reads your location or IP address.

## What leaves your device

To work, the app has to talk to public networks and to a few services that AuTrade runs:

- **Blockchain nodes** receive your public addresses to read balances and to broadcast the transactions you approve. For ETH and USDC these are public nodes run by others: ethereum-rpc.publicnode.com, eth.drpc.org and 1rpc.io. For BTC they will be AuTrade's own servers.
- **The peer-to-peer trading network** receives your public orders and the data needed to complete a swap with another trader. AuTrade runs two of its seed nodes (seed1.autrade.io and seed2.autrade.io).
- **Public price sources** receive requests for market prices.
- **Block explorers** (etherscan.io for ETH and USDC, blockchair.com for BTC, explorer.autrade.io for AU) receive your address or a transaction ID only when you open a link to them. AuTrade does not list past ETH and USDC transactions itself yet, so it sends your address to no history service.
- **The AU discount service** (relay.autrade.io) is used only when you prove AU for the 0.05% fee or view your wallet's AU balance. It receives your AU address, the message you sign with it and your trading wallet's public key, and reads the address's AU balance from AuTrade's own AurumCoin node. It does not keep the signed message. It keeps the link between your AU address and your trading key, so the discount can renew without a new signature, until you unlink it or a newer link replaces it (at most 3 trading wallets per AU address). For the daily limit on new links it keeps a record of each new link for about 24 hours. It stores addresses and keys only as keyed hashes, not as readable text. The proof your trade partner receives shows a reference code, not your AU address.
- **The one-time AU sale**, once it opens and only if you use it, receives the AU address you give and the BTC payment you send to the address it shows you. It keeps the order for bookkeeping: the AU address, the BTC payment's transaction ID, amount and sending addresses, and the transaction that delivers the AU. These records are kept for 7 years.
- **Bug reports and suggestions** leave your device only when you send one from Report a bug. A report holds your text, the screenshot (you can draw over anything private first; screens with your recovery phrase are never captured), your email address if you give one, and the app version, platform and language. It holds no wallet name, address, balance, key or log. It goes to AuTrade's own report service, which emails it to the developers and keeps no copy and no IP address. The email stays in the developers' mailbox. If you gave your email address and want your report deleted, send a new report from Report a bug with the same email address and ask for it; we delete both.

## Security logs

Our servers record IP addresses in security logs to protect against attacks and keep them up to 30 days. They are not linked to a wallet, address or trade.

Like any internet service, the services above, ours included, can see your IP address while they answer you. You can use a VPN or Tor if you want to hide it.

## Under 18

AuTrade is not meant for anyone under 18 or under the age of majority where they live. See the Terms of Service, section 3.

## Translations

This notice is written in English. Translations are made with care to match the English text. For legal reasons only the English version is binding: if a translation differs from it, the English version governs.

## Contact

For questions about privacy, use Report a bug in the app, or open an issue in the project's public source-code repository. Do not post private details in a public issue.
