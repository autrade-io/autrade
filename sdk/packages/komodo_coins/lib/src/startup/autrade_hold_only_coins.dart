/// AuTrade: coins the swap engine knows only so it can derive the wallet's
/// own address and key for them from the recovery phrase (get_private_keys,
/// which works offline). They are not assets in the app, never activated,
/// and never traded: `wallet_only` is true and there is no `mm2` flag, so
/// the engine refuses orders and swaps for them.
///
/// AU (AurumCoin) mainnet values from src/kernel/chainparams.cpp in
/// github.com/aurumcoin-au/Aurumcoin-AU: P2PKH version 0, P2SH 5, WIF 128.
/// Derivation m/44'/7979'/0'/0/0. AurumCoin has no registered SLIP-44 coin
/// type (the symbol AU there belongs to another coin), so AuTrade uses its
/// own number, 7979 (the AuTrade network id), which SLIP-44 does not list.
/// It is not 0 (Bitcoin), so the AU key can never be any of the wallet's
/// Bitcoin keys under m/44', m/49', m/84' or m/86', and importing it into
/// an AurumCoin wallet gives away no Bitcoin key. The key can be found again
/// with the recovery phrase in any BIP44 tool that takes a custom path, and
/// its WIF imported into an AurumCoin wallet.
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
    'derivation_path': "m/44'/7979'",
    'sign_message_prefix': 'Bitcoin Signed Message:\n',
  },
];
