// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:web_dex/services/storage/base_storage.dart';
import 'package:web_dex/services/storage/get_storage.dart';

/// The effective date of the Terms of Service and EULA the user agrees to.
/// Change it when the terms change, so every wallet is asked again.
const String autradeTermsVersion = '2026-12-20';

/// Remembers, per wallet on this device, which version of the terms the
/// user agreed to with an active tick. Wallet sign-in asks again when there
/// is no record for the current version, so a password manager's autofill or
/// Enter can never count as consent.
class TermsConsent {
  /// Uses [storage] (the app's storage by default).
  TermsConsent({BaseStorage? storage}) : _storage = storage ?? getStorage();

  final BaseStorage _storage;

  /// Storage key for the consent record of [walletName].
  static String _key(String walletName) => 'autrade.termsConsent:$walletName';

  /// True when [walletName] agreed to [autradeTermsVersion]. A read error
  /// counts as no consent. Never throws.
  Future<bool> hasConsent(String walletName) async {
    try {
      return await _storage.read(_key(walletName)) == autradeTermsVersion;
    } catch (_) {
      return false;
    }
  }

  /// Records that [walletName] agreed to [autradeTermsVersion]. Call only
  /// after the user actively ticked the box.
  Future<void> record(String walletName) =>
      _storage.write(_key(walletName), autradeTermsVersion);
}

/// Sign-in may go ahead only when nothing is loading and, if the terms must
/// be accepted, the user has ticked the box. Unknown (still loading) counts
/// as needing consent.
bool canSubmitLogin({
  required bool isLoading,
  required bool? consentNeeded,
  required bool consentTicked,
}) => !isLoading && (consentNeeded == false || consentTicked);
