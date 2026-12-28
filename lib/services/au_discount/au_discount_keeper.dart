// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_discount/au_restore_key.dart';
import 'package:web_dex/services/au_hold/au_hold_wallet.dart';
import 'package:web_dex/services/au_hold/au_message_signer.dart';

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

  /// Storage key for the address whose restore entry the relay stored.
  static String _savedKey(String takerKey) =>
      'autrade.auRestoreSaved.$takerKey';

  /// Storage key for turning off the automatic AU link restore.
  static String _offKey(String takerKey) => 'autrade.auRestoreOff.$takerKey';

  /// The AU address whose restore entry this device has seen the relay
  /// store, or null.
  Future<String?> restoreSavedFor(String takerKey) async =>
      (await SharedPreferences.getInstance()).getString(_savedKey(takerKey));

  /// Records [address] as stored at the relay for this wallet, or clears it.
  Future<void> setRestoreSaved(String takerKey, String? address) async {
    final prefs = await SharedPreferences.getInstance();
    if (address == null) {
      await prefs.remove(_savedKey(takerKey));
    } else {
      await prefs.setString(_savedKey(takerKey), address);
    }
  }

  /// True when this device lost its place for [takerKey] (another device
  /// took it, or the link was removed), so it does not take one back by
  /// itself; signing on the discount screen clears this.
  Future<bool> restoreOff(String takerKey) async =>
      (await SharedPreferences.getInstance()).getBool(_offKey(takerKey)) ??
      false;

  /// Turns the automatic AU link restore off or on for this wallet.
  Future<void> setRestoreOff(String takerKey, bool off) async {
    final prefs = await SharedPreferences.getInstance();
    if (off) {
      await prefs.setBool(_offKey(takerKey), true);
    } else {
      await prefs.remove(_offKey(takerKey));
    }
  }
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
    Future<String> Function(KomodoDefiSdk)? takerKeyOf,
    Future<AuRestoreKey?> Function(KomodoDefiSdk)? restoreKeyOf,
  }) : _service = service ?? AuDiscountService(),
       _store = store ?? const AuLinkStore(),
       _engine = engine ?? AuDiscountEngine.apply,
       _takerKeyOf = takerKeyOf ?? AuDiscountService.takerKey,
       _restoreKeyOf = restoreKeyOf ?? _walletRestoreKey;

  /// The wallet's restore key, or null when it has none (not an HD wallet,
  /// or the engine cannot give the key).
  static Future<AuRestoreKey?> _walletRestoreKey(KomodoDefiSdk sdk) async {
    try {
      return await AuHoldWallet.restoreKey(sdk);
    } catch (_) {
      return null;
    }
  }

  /// The keeper the app uses.
  static final AuDiscountKeeper instance = AuDiscountKeeper();

  final AuDiscountService _service;
  final AuLinkStore _store;
  final Future<bool> Function(KomodoDefiSdk, Map<String, dynamic>?) _engine;
  final Future<String> Function(KomodoDefiSdk) _takerKeyOf;
  final Future<AuRestoreKey?> Function(KomodoDefiSdk) _restoreKeyOf;

  /// When this session last asked the relay to restore each taker key's
  /// link, so a device with no link asks at most every [restoreEvery].
  final Map<String, DateTime> _restoreTried = {};

  /// How often a device with no link asks again (the computer that holds
  /// the link may not have stored its restore entry yet).
  static const Duration restoreEvery = Duration(minutes: 2);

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
      final takerKey = await _takerKeyOf(sdk);
      var link = await _store.readLink(takerKey);
      // A wallet restored from its recovery phrase on this device: get the
      // link back from the relay, with no new AU signature.
      link ??= await _tryRestore(sdk, takerKey);
      final address = link?.address;
      linkedAddress.value = address;
      if (link == null || address == null) {
        await _setProof(sdk, null);
        lastIssue.value = null;
        return;
      }
      // Until the relay has stored this link's restore entry, send it with
      // the renewal, so the wallet's other devices can restore the link.
      final saved = await _store.restoreSavedFor(takerKey) == address;
      final restoreKey = saved ? null : await _restoreKeyOf(sdk);
      final proof = await _service.renew(
        address: address,
        takerKey: takerKey,
        linkToken: link.token,
        restore: restoreKey == null ? null : restoreFields(restoreKey, address),
      );
      // An older link gets its token on the first renewal: keep it.
      if (proof.linkToken != null && proof.linkToken != link.token) {
        await _store.write(takerKey, address, proof.linkToken);
      }
      if (proof.restoreSaved) await _store.setRestoreSaved(takerKey, address);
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
        // The relay no longer knows the pair, or another device took this
        // one's place: sign again to link it. The device does not take a
        // place back by itself, so four devices never push each other out.
        try {
          final takerKey = await _takerKeyOf(sdk);
          await _store.remove(takerKey);
          await _store.setRestoreSaved(takerKey, null);
          await _store.setRestoreOff(takerKey, true);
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
    AuDiscountProof proof, {
    bool restoreSent = false,
  }) async {
    await _setProof(sdk, proof);
    lastIssue.value = null;
    final linked = proof.eligible || proof.waitForConfirmations;
    if (!linked) return;
    final takerKey = await _takerKeyOf(sdk);
    await _store.write(takerKey, address, proof.linkToken);
    await _store.setRestoreOff(takerKey, false);
    if (restoreSent) await _store.setRestoreSaved(takerKey, address);
    linkedAddress.value = address;
  }

  /// The restore entry for [address]: the restore id and the address sealed
  /// with the wallet's box key.
  ({String id, String box}) restoreFields(AuRestoreKey key, String address) =>
      (id: key.id, box: key.seal(address));

  /// The restore entry to send with a new signature for [address], or null
  /// when the wallet has no restore key.
  Future<({String id, String box})?> restoreFor(
    KomodoDefiSdk sdk,
    String address,
  ) async {
    final key = await _restoreKeyOf(sdk);
    return key == null ? null : restoreFields(key, address);
  }

  /// Asks the relay for the links this wallet keeps restore entries for and
  /// stores the first whose box this wallet opens. Null when there is none,
  /// this device gave its place up, or it asked a short while ago.
  Future<AuLink?> _tryRestore(KomodoDefiSdk sdk, String takerKey) async {
    if (await _store.restoreOff(takerKey)) return null;
    final last = _restoreTried[takerKey];
    final now = DateTime.now();
    if (last != null && now.difference(last) < restoreEvery) return null;
    _restoreTried[takerKey] = now;
    final key = await _restoreKeyOf(sdk);
    if (key == null) return null;
    return restoreLink(takerKey: takerKey, key: key);
  }

  /// The restore step itself, without the engine: asks the relay, opens the
  /// boxes with [key] and stores the first link that opens. Relay errors
  /// give null (the standard fee applies; the next sign-in asks again).
  Future<AuLink?> restoreLink({
    required String takerKey,
    required AuRestoreKey key,
  }) async {
    final List<({String box, String linkToken})> found;
    try {
      found = await _service.restore(takerKey: takerKey, restoreId: key.id);
    } on AuDiscountError {
      return null;
    }
    for (final f in found) {
      final address = key.open(f.box);
      if (address == null || !AuMessageSigner.isAuAddress(address)) continue;
      await _store.write(takerKey, address, f.linkToken);
      await _store.setRestoreSaved(takerKey, address);
      return AuLink(address, f.linkToken);
    }
    return null;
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
    final takerKey = await _takerKeyOf(sdk);
    final address = await AuHoldWallet.readAddress(sdk);
    final challenge = await _service.createChallenge(
      address: address,
      takerKey: takerKey,
    );
    final signed = await AuHoldWallet.sign(sdk, challenge.message);
    final restore = await restoreFor(sdk, signed.address);
    final proof = await _service.attest(
      address: signed.address,
      challengeId: challenge.id,
      signature: signed.signature,
      takerKey: takerKey,
      previousLinkToken: await previousToken(takerKey, signed.address),
      restore: restore,
    );
    await remember(sdk, signed.address, proof, restoreSent: restore != null);
    return proof;
  }

  /// Removes the link at the relay and in this browser. The local link is
  /// removed even if the relay cannot be reached.
  /// Rethrows the relay's [AuDiscountError] after the local cleanup.
  ///
  /// The relay ends the link on every device of the wallet; this device then
  /// does not restore it by itself.
  Future<void> unlink(KomodoDefiSdk sdk) async {
    final takerKey = await _takerKeyOf(sdk);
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
      await _store.setRestoreSaved(takerKey, null);
      await _store.setRestoreOff(takerKey, true);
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
