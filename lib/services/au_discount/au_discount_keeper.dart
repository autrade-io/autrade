import 'package:flutter/foundation.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_hold_wallet.dart';

/// Remembers which AU address each trading wallet linked, in this browser
/// only. It holds no secret: the address and the wallet's public taker key.
class AuLinkStore {
  const AuLinkStore();

  static String _key(String takerKey) => 'autrade.auLink.$takerKey';

  Future<String?> read(String takerKey) async =>
      (await SharedPreferences.getInstance()).getString(_key(takerKey));

  Future<void> write(String takerKey, String address) async =>
      (await SharedPreferences.getInstance()).setString(
        _key(takerKey),
        address,
      );

  Future<void> remove(String takerKey) async =>
      (await SharedPreferences.getInstance()).remove(_key(takerKey));
}

/// Keeps the AU discount proof fresh: the user signs once, and after that
/// the app asks the relay for a new 10-minute proof on sign-in, on the AU
/// discount screen and on the swap form, with no new signature. The relay
/// checks the balance each time. If the relay cannot be reached, the proof
/// is cleared and the standard rate shows; trading is never blocked.
class AuDiscountKeeper {
  AuDiscountKeeper({AuDiscountService? service, AuLinkStore? store})
    : _service = service ?? AuDiscountService(),
      _store = store ?? const AuLinkStore();

  static final AuDiscountKeeper instance = AuDiscountKeeper();

  final AuDiscountService _service;
  final AuLinkStore _store;

  /// The AU address linked to the signed-in trading wallet, if any.
  final ValueNotifier<String?> linkedAddress = ValueNotifier<String?>(null);

  /// The relay's error code from the last renewal, or null if it worked.
  final ValueNotifier<String?> lastIssue = ValueNotifier<String?>(null);

  /// True when the last renewal failed because the service was down or
  /// busy, false when the proof itself failed. Either way: standard fee.
  bool lastIssueWasOutage = false;

  Future<void>? _running;
  DateTime? _lastTry;

  /// Renews the proof unless a valid one has more than a minute left.
  /// Without [force], it tries at most every 30 seconds.
  Future<void> refresh(KomodoDefiSdk sdk, {bool force = false}) {
    final now = DateTime.now();
    final proof = auDiscountProof.value;
    if (!force) {
      if (proof != null &&
          proof.isValidAt(now.add(const Duration(minutes: 1)))) {
        return Future.value();
      }
      final last = _lastTry;
      if (last != null && now.difference(last) < const Duration(seconds: 30)) {
        return Future.value();
      }
    }
    return _running ??= _renew(sdk).whenComplete(() => _running = null);
  }

  Future<void> _renew(KomodoDefiSdk sdk) async {
    _lastTry = DateTime.now();
    try {
      final takerKey = await AuDiscountService.takerKey(sdk);
      final address = await _store.read(takerKey);
      linkedAddress.value = address;
      if (address == null) {
        auDiscountProof.value = null;
        lastIssue.value = null;
        return;
      }
      auDiscountProof.value = await _service.renew(
        address: address,
        takerKey: takerKey,
      );
      lastIssue.value = null;
    } on AuDiscountError catch (e) {
      auDiscountProof.value = null;
      if (e.code == 'NOT_LINKED') {
        // The relay no longer knows the pair: sign again to link it.
        try {
          await _store.remove(await AuDiscountService.takerKey(sdk));
        } catch (_) {}
        linkedAddress.value = null;
        lastIssue.value = null;
      } else {
        lastIssueWasOutage = e.serviceDown;
        lastIssue.value = e.code;
      }
    } catch (_) {
      auDiscountProof.value = null;
      lastIssueWasOutage = true;
      lastIssue.value = AuDiscountError.unreachable;
    }
  }

  /// Called after a successful signature on the AU discount screen.
  Future<void> remember(
    KomodoDefiSdk sdk,
    String address,
    AuDiscountProof proof,
  ) async {
    auDiscountProof.value = proof;
    lastIssue.value = null;
    final linked = proof.eligible || proof.waitForConfirmations;
    if (!linked) return;
    final takerKey = await AuDiscountService.takerKey(sdk);
    await _store.write(takerKey, address);
    linkedAddress.value = address;
  }

  /// Proves the wallet's own AU address with no AurumCoin wallet: asks the
  /// relay for its one-time message, signs it with the wallet's AU key and
  /// sends the signature. Same rules and limits as a signature pasted by
  /// hand. Throws [AuDiscountError] or [AuHoldError].
  Future<AuDiscountProof> linkHoldAddress(KomodoDefiSdk sdk) async {
    final takerKey = await AuDiscountService.takerKey(sdk);
    final address = await AuHoldWallet.readAddress(sdk);
    final challenge = await _service.createChallenge(
      address: address,
      takerKey: takerKey,
    );
    final signed = await AuHoldWallet.sign(sdk, challenge.message);
    final proof = await _service.attest(
      address: signed.address,
      challengeId: challenge.id,
      signature: signed.signature,
      takerKey: takerKey,
    );
    await remember(sdk, signed.address, proof);
    return proof;
  }

  /// Removes the link at the relay and in this browser. The local link is
  /// removed even if the relay cannot be reached.
  Future<void> unlink(KomodoDefiSdk sdk) async {
    final takerKey = await AuDiscountService.takerKey(sdk);
    final address = linkedAddress.value ?? await _store.read(takerKey);
    try {
      if (address != null) {
        await _service.unlink(address: address, takerKey: takerKey);
      }
    } finally {
      await _store.remove(takerKey);
      linkedAddress.value = null;
      auDiscountProof.value = null;
      lastIssue.value = null;
    }
  }

  /// On sign-out: forget the proof shown for the previous wallet.
  void clear() {
    AuHoldWallet.clear();
    auDiscountProof.value = null;
    linkedAddress.value = null;
    lastIssue.value = null;
    _lastTry = null;
  }
}
