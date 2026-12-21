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
  TermsConsent({BaseStorage? storage}) : _storage = storage ?? getStorage();

  final BaseStorage _storage;

  static String _key(String walletName) => 'autrade.termsConsent:$walletName';

  Future<bool> hasConsent(String walletName) async {
    try {
      return await _storage.read(_key(walletName)) == autradeTermsVersion;
    } catch (_) {
      return false;
    }
  }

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
