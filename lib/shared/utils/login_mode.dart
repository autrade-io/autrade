// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'package:komodo_defi_types/komodo_defi_types.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/services/storage/get_storage.dart';
import 'package:web_dex/shared/constants.dart';

/// The wallet type used to log in. AuTrade wallets are always multi-address
/// (HD): a wallet made from a BIP39 seed logs in as HD, so the same seed
/// always shows the same addresses. Only a seed that is not BIP39 (an old
/// single-address wallet) logs in as single-address, because it cannot be HD.
/// While the seed type is not yet known, the wallet's saved type is used.
///
/// [isBip39Seed] is null while unknown. Returns [WalletType.hdwallet],
/// [WalletType.iguana] or [savedType].
WalletType loginWalletType({
  required bool? isBip39Seed,
  required WalletType savedType,
}) {
  if (isBip39Seed == true) return WalletType.hdwallet;
  if (isBip39Seed == false) return WalletType.iguana;
  return savedType;
}

/// Whether Quick Login currently remembers the wallet with this name, so the
/// login switch can start on and a login does not forget it by accident.
///
/// Reads the stored Quick Login entry, in its map, JSON text or plain name
/// form. Never throws: any read error counts as not remembered.
Future<bool> isRememberedWallet(String walletName) async {
  try {
    final stored = await getStorage().read(lastLoggedInWalletKey);
    if (stored == null) return false;
    if (stored is Map<String, dynamic>) {
      return WalletId.fromJson(stored).name == walletName;
    }
    if (stored is String) {
      try {
        final map = jsonDecode(stored) as Map<String, dynamic>;
        return WalletId.fromJson(map).name == walletName;
      } catch (_) {
        return stored == walletName;
      }
    }
  } catch (_) {
    return false;
  }
  return false;
}
