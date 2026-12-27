import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_hold_wallet.dart';

/// One stored link: the AU address and the relay's link token (null for a
/// link stored before link tokens existed).
class AuLink {
  const AuLink(this.address, this.token);

  /// The linked AU address.
  final String address;

  /// The link token the relay asks for to renew or unlink.
  final String? token;
}

/// Remembers which AU address each trading wallet linked, in this browser
/// only, with the relay's link token for that link. The token only lets this
/// browser renew or unlink the link; it moves no coins. Each browser or
/// installed app signs once for itself: the relay keeps a token for up to 3
/// devices of one wallet, so linking on a new one does not cancel the others.
class AuLinkStore {
  const AuLinkStore();

  /// Storage key for the link of [takerKey].
  static String _key(String takerKey) => 'autrade.auLink.$takerKey';

  /// The link of [takerKey], or null. An older entry holds just the address.
  Future<AuLink?> readLink(String takerKey) async {
    final raw = (await SharedPreferences.getInstance()).getString(
      _key(takerKey),
    );
    if (raw == null) return null;
    if (raw.startsWith('{')) {
      try {
        final m = jsonDecode(raw);
        if (m is Map && m['a'] is String) {
          return AuLink(
            m['a'] as String,
            m['t'] is String ? m['t'] as String : null,
          );
        }
      } catch (_) {}
      return null;
    }
    return AuLink(raw, null);
  }

  /// The AU address linked to [takerKey], or null.
  Future<String?> read(String takerKey) async =>
      (await readLink(takerKey))?.address;

  /// Stores [address] (and [token], when given) as the link of [takerKey].
  Future<void> write(String takerKey, String address, [String? token]) async =>
      (await SharedPreferences.getInstance()).setString(
        _key(takerKey),
        jsonEncode({'a': address, if (token != null) 't': token}),
      );

  /// Forgets the link of [takerKey].
  Future<void> remove(String takerKey) async =>
      (await SharedPreferences.getInstance()).remove(_key(takerKey));
}

/// Keeps the AU discount proof fresh: the user signs once, and after that
/// the app asks the relay for a new 10-minute proof on sign-in, on the AU
/// discount screen and while the swap form is open, with no new signature.
/// The relay checks the balance each time. Each proof goes to the swap
/// engine, which applies 0.05% to swaps started as a taker. If the relay
/// cannot be reached, the proof is cleared, the engine drops it and the
/// standard rate applies; trading is never blocked.
class AuDiscountKeeper {
  /// Uses [service], [store] and [engine] when given (for tests), else the
  /// defaults.
  AuDiscountKeeper({
    AuDiscountService? service,
    AuLinkStore? store,
    Future<bool> Function(KomodoDefiSdk, Map<String, dynamic>?)? engine,
  }) : _service = service ?? AuDiscountService(),
       _store = store ?? const AuLinkStore(),
       _engine = engine ?? AuDiscountEngine.apply;

  /// The keeper the app uses.
  static final AuDiscountKeeper instance = AuDiscountKeeper();

  final AuDiscountService _service;
  final AuLinkStore _store;
  final Future<bool> Function(KomodoDefiSdk, Map<String, dynamic>?) _engine;

  /// The AU address linked to the signed-in trading wallet, if any.
  final ValueNotifier<String?> linkedAddress = ValueNotifier<String?>(null);

  /// The relay's error code from the last renewal, or null if it worked.
  final ValueNotifier<String?> lastIssue = ValueNotifier<String?>(null);

  /// True when the last renewal failed because the service was down or
  /// busy, false when the proof itself failed. Either way: standard fee.
  bool lastIssueWasOutage = false;

  Future<void>? _running;
  DateTime? _lastTry;

  /// The engine sends a proof only while it has 3 more minutes, so the app
  /// renews it when less than this is left.
  static const Duration renewBefore = Duration(minutes: 5);

  /// Renews the proof unless a valid one has more than [renewBefore] left.
  /// Without [force], it tries at most every 30 seconds.
  ///
  /// Calls that arrive while a renewal runs share it. Never throws: failures
  /// end up in [lastIssue] and clear the proof.
  Future<void> refresh(KomodoDefiSdk sdk, {bool force = false}) {
    final now = DateTime.now();
    final proof = auDiscountProof.value;
    if (!force) {
      if (proof != null && proof.isValidAt(now.add(renewBefore))) {
        return Future.value();
      }
      final last = _lastTry;
      if (last != null && now.difference(last) < const Duration(seconds: 30)) {
        return Future.value();
      }
    }
    return _running ??= _renew(sdk).whenComplete(() => _running = null);
  }

  /// Reads the link for the current wallet and asks the relay for a new proof.
  ///
  /// Clears the proof on any failure. On NOT_LINKED the local link is removed
  /// too, so the user signs again. Never throws.
  Future<void> _renew(KomodoDefiSdk sdk) async {
    _lastTry = DateTime.now();
    try {
      final takerKey = await AuDiscountService.takerKey(sdk);
      final link = await _store.readLink(takerKey);
      final address = link?.address;
      linkedAddress.value = address;
      if (link == null || address == null) {
        await _setProof(sdk, null);
        lastIssue.value = null;
        return;
      }
      final proof = await _service.renew(
        address: address,
        takerKey: takerKey,
        linkToken: link.token,
      );
      // An older link gets its token on the first renewal: keep it.
      if (proof.linkToken != null && proof.linkToken != link.token) {
        await _store.write(takerKey, address, proof.linkToken);
      }
      await _setProof(sdk, proof);
      lastIssue.value = null;
    } on AuDiscountError catch (e) {
      // The service is down or busy: a proof that is still valid keeps
      // working until it expires (the engine checks it again anyway).
      if (e.serviceDown && _stillValid()) {
        lastIssueWasOutage = true;
        lastIssue.value = e.code;
        return;
      }
      await _setProof(sdk, null);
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
      lastIssueWasOutage = true;
      lastIssue.value = AuDiscountError.unreachable;
      if (_stillValid()) return;
      await _setProof(sdk, null);
    }
  }

  /// True while the current proof is eligible, applied and not yet expired.
  bool _stillValid() {
    final proof = auDiscountProof.value;
    return proof != null && proof.discountAt(DateTime.now());
  }

  /// Shows [proof] and hands its attestation to the swap engine (or removes
  /// the engine's one when there is no eligible proof).
  Future<void> _setProof(KomodoDefiSdk sdk, AuDiscountProof? proof) async {
    final attestation = proof != null && proof.eligible
        ? proof.attestation
        : null;
    final applied = await _engine(sdk, attestation);
    auDiscountProof.value = proof?.withApplied(applied && attestation != null);
  }

  /// Called after a successful signature on the AU discount screen.
  ///
  /// Shows [proof] at once, and links [address] to this wallet's taker key
  /// when the proof is eligible or waits only for confirmations. Throws
  /// [AuDiscountError] when the taker key cannot be read.
  Future<void> remember(
    KomodoDefiSdk sdk,
    String address,
    AuDiscountProof proof,
  ) async {
    await _setProof(sdk, proof);
    lastIssue.value = null;
    final linked = proof.eligible || proof.waitForConfirmations;
    if (!linked) return;
    final takerKey = await AuDiscountService.takerKey(sdk);
    await _store.write(takerKey, address, proof.linkToken);
    linkedAddress.value = address;
  }

  /// The link token this device holds for [takerKey] and [address], given
  /// back to the relay when the device signs again. Null when it has none.
  Future<String?> previousToken(String takerKey, String address) async {
    final link = await _store.readLink(takerKey);
    return link != null && link.address == address ? link.token : null;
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
      previousLinkToken: await previousToken(takerKey, signed.address),
    );
    await remember(sdk, signed.address, proof);
    return proof;
  }

  /// Removes the link at the relay and in this browser. The local link is
  /// removed even if the relay cannot be reached.
  /// Rethrows the relay's [AuDiscountError] after the local cleanup.
  Future<void> unlink(KomodoDefiSdk sdk) async {
    final takerKey = await AuDiscountService.takerKey(sdk);
    final link = await _store.readLink(takerKey);
    final address = linkedAddress.value ?? link?.address;
    try {
      if (address != null) {
        await _service.unlink(
          address: address,
          takerKey: takerKey,
          linkToken: link?.address == address ? link?.token : null,
        );
      }
    } finally {
      await _store.remove(takerKey);
      linkedAddress.value = null;
      await _setProof(sdk, null);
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
