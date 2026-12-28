// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/foundation.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/services/au_discount/au_restore_key.dart';
import 'package:web_dex/services/au_hold/au_message_signer.dart';

/// The AuTrade wallet's own AU address, for holding AU only.
///
/// The swap engine derives it from the wallet's recovery phrase
/// (m/44'/7979'/0'/0/0, see autrade_hold_only_coins.dart in the SDK) with
/// get_private_keys, which works offline: AU is never activated, has no
/// network connection in the app, and cannot be sent or traded here. The
/// balance comes from the AU discount service. The key is asked for only
/// to sign one discount message and is not kept.
class AuHoldWallet {
  AuHoldWallet._();

  /// AurumCoin's ticker in the engine.
  static const String ticker = 'AU';

  /// The address of the signed-in wallet, once read. Not secret.
  static final ValueNotifier<String?> address = ValueNotifier<String?>(null);

  /// Asks the engine for the AU key at index 0 and checks that the engine's
  /// address matches the one this signer derives from the key.
  ///
  /// Throws [AuHoldError]: [AuHoldError.notHd] for a non-HD wallet,
  /// [AuHoldError.mismatch] when the addresses differ, or
  /// [AuHoldError.engine] for any other engine failure.
  /// Security: the returned WIF is used at once and never stored or logged.
  static Future<({String address, String wif})> _key(KomodoDefiSdk sdk) async {
    final Map<String, dynamic> response;
    try {
      response = await sdk.client.executeRpc(<String, dynamic>{
        'mmrpc': '2.0',
        'method': 'get_private_keys',
        'params': <String, dynamic>{
          'coins': [ticker],
          'mode': 'hd',
          'start_index': 0,
          'end_index': 0,
          'account_index': 0,
        },
      });
    } catch (_) {
      throw const AuHoldError(AuHoldError.engine);
    }
    final result = response['result'];
    if (result is! List || result.isEmpty) {
      throw AuHoldError(
        response['error_type'] == 'KeyDerivationFailed'
            ? AuHoldError.notHd
            : AuHoldError.engine,
      );
    }
    final coin = result.first;
    final list = coin is Map ? coin['addresses'] : null;
    final first = list is List && list.isNotEmpty ? list.first : null;
    final addr = first is Map ? first['address'] : null;
    final wif = first is Map ? first['priv_key'] : null;
    if (addr is! String || wif is! String) {
      throw const AuHoldError(AuHoldError.engine);
    }
    // The engine and this signer must agree on the address, or the
    // signature would be for another address.
    if (!AuMessageSigner.isAuAddress(addr) ||
        AuMessageSigner.addressFromWif(wif) != addr) {
      throw const AuHoldError(AuHoldError.mismatch);
    }
    return (address: addr, wif: wif);
  }

  /// Reads the wallet's AU address (no key leaves this call).
  /// Also sets [address]. Throws [AuHoldError].
  static Future<String> readAddress(KomodoDefiSdk sdk) async {
    final k = await _key(sdk);
    address.value = k.address;
    return k.address;
  }

  /// Signs [message] with the wallet's AU key and returns the address and
  /// the base64 signature. The key is used for this one signature only.
  /// Also sets [address]. Throws [AuHoldError].
  static Future<({String address, String signature})> sign(
    KomodoDefiSdk sdk,
    String message,
  ) async {
    final k = await _key(sdk);
    address.value = k.address;
    return (
      address: k.address,
      signature: AuMessageSigner.sign(k.wif, message),
    );
  }

  /// The values that let this wallet, restored on another device, get its
  /// AU discount link back (see [AuRestoreKey]). They come from the wallet's
  /// AU key, which is used for this only and not kept. Throws [AuHoldError].
  static Future<AuRestoreKey> restoreKey(KomodoDefiSdk sdk) async {
    final k = await _key(sdk);
    return AuRestoreKey.fromSecret(AuMessageSigner.decodeWif(k.wif).secret);
  }

  /// On sign-out.
  /// Forgets the address shown for the previous wallet.
  static void clear() => address.value = null;
}

/// Why the wallet's own AU address could not be read or used.
class AuHoldError implements Exception {
  const AuHoldError(this.code);

  final String code;

  /// The swap engine could not give the AU key (for example an older build).
  static const String engine = 'AU_HOLD_ENGINE';

  /// The wallet is not an HD wallet, so it has no AU address of its own.
  static const String notHd = 'AU_HOLD_NOT_HD';

  /// The engine's address and the signer's do not match.
  static const String mismatch = 'AU_HOLD_MISMATCH';

  /// Shows the error code, for logs and tests.
  @override
  String toString() => 'AuHoldError($code)';
}
