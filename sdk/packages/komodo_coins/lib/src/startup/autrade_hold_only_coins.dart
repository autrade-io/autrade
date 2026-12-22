/// AuTrade: coins the swap engine knows only so it can derive the wallet's
/// own address and key for them from the recovery phrase (get_private_keys,
/// which works offline). They are not assets in the app, never activated,
/// and never traded: `wallet_only` is true and there is no `mm2` flag, so
/// the engine refuses orders and swaps for them.
///
/// AU (AurumCoin) mainnet values from src/kernel/chainparams.cpp in
/// github.com/aurumcoin-au/Aurumcoin-AU: P2PKH version 0, P2SH 5, WIF 128.
/// Derivation m/44'/0'/0'/0/0, so the same key can be found again with the
/// recovery phrase in any BIP44 tool and its WIF imported into an AurumCoin
/// wallet.
const List<Map<String, dynamic>> autradeHoldOnlyCoins = [
  {
    'coin': 'AU',
    'name': 'aurumcoin',
    'fname': 'AurumCoin',
    'type': 'UTXO',
    'protocol': {'type': 'UTXO'},
    'pubtype': 0,
    'p2shtype': 5,
    'wiftype': 128,
    'txfee': 10000,
    'decimals': 8,
    'required_confirmations': 6,
    'wallet_only': true,
    'derivation_path': "m/44'/0'",
    'sign_message_prefix': 'Bitcoin Signed Message:\n',
  },
];
