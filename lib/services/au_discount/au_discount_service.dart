// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/app_config/app_config.dart';

/// The proof a user gets after signing the relay's message with their AU
/// wallet. The app shows it on the fees and swap screens; the swap engine
/// does not apply the 0.05% rate yet, so every swap still pays 0.10%.
@immutable
class AuDiscountProof {
  const AuDiscountProof({
    required this.address,
    required this.eligible,
    required this.expiresAt,
    this.waitForConfirmations = false,
    this.blockHeight,
    this.sourceMode,
    this.attestation,
    this.applied = false,
    this.linkToken,
    this.restoreSaved = false,
  });

  /// The AU address the user proved. It stays in memory on this device only.
  final String address;

  /// True when the address holds at least 0.001 AU.
  final bool eligible;

  /// When the relay's attestation stops being valid.
  final DateTime expiresAt;

  /// True when the address would qualify, but some of its AU is too new
  /// (fewer than 6 confirmations).
  final bool waitForConfirmations;

  /// The AU block height the service checked at, when it says.
  final int? blockHeight;

  /// How the service counted the coins: full_scan (the node listed them) or
  /// holder_outpoints (the holder named them and the node checked each).
  final String? sourceMode;

  /// The relay's signed attestation, as it came. The app hands it to the
  /// swap engine, which checks it again and sends it to the maker.
  final Map<String, dynamic>? attestation;

  /// True when the swap engine accepted the attestation, so a swap started
  /// now as a taker pays 0.05%.
  final bool applied;

  /// The link token the relay gave with this proof (after a signature, or
  /// on the first renewal of an older link). The app keeps it with the link
  /// and shows it to renew or unlink, so nobody else can remove the link.
  final String? linkToken;

  /// True when the relay stored this wallet's restore entry with a renewal.
  final bool restoreSaved;

  /// True while [now] is before [expiresAt].
  bool isValidAt(DateTime now) => now.isBefore(expiresAt);

  /// True when a swap started at [now] pays the 0.05% rate.
  bool discountAt(DateTime now) => eligible && applied && isValidAt(now);

  /// A copy of this proof with [applied] set to [value].
  AuDiscountProof withApplied(bool value) => AuDiscountProof(
    address: address,
    eligible: eligible,
    expiresAt: expiresAt,
    waitForConfirmations: waitForConfirmations,
    blockHeight: blockHeight,
    sourceMode: sourceMode,
    attestation: attestation,
    applied: value,
    linkToken: linkToken,
    restoreSaved: restoreSaved,
  );
}

/// Hands the relay's attestation to the swap engine. The engine checks the
/// relay key, the signature, the expiry and the wallet key itself. A swap
/// started as a taker then sends the attestation to the maker, and both
/// sides use 0.05%. Without it, or if the engine refuses it, swaps pay 0.10%.
class AuDiscountEngine {
  const AuDiscountEngine._();

  /// Gives the engine [attestation], or removes the one it holds when null.
  /// Returns true when the engine will use it for new swaps.
  static Future<bool> apply(
    KomodoDefiSdk sdk,
    Map<String, dynamic>? attestation,
  ) async {
    try {
      final response = await sdk.client.executeRpc(<String, dynamic>{
        'mmrpc': '2.0',
        'method': 'autrade_set_au_attestation',
        'params': <String, dynamic>{'attestation': attestation},
      });
      final result = response['result'];
      return attestation != null && result is Map && result['active'] == true;
    } catch (_) {
      return false;
    }
  }
}

/// The proof from this session, so the fees and swap screens can show it.
/// Kept in memory only: it lasts minutes and holds the AU address.
final ValueNotifier<AuDiscountProof?> auDiscountProof =
    ValueNotifier<AuDiscountProof?>(null);

/// An error from the relay, by its code. [code] is one of the relay's error
/// codes, or [AuDiscountError.unreachable] when the relay did not answer.
class AuDiscountError implements Exception {
  const AuDiscountError(this.code, [this.kind]);

  final String code;

  /// The relay's kind of error, when it gives one: service_unavailable,
  /// rate_limited, verification_failed, needs_outpoints or bad_request.
  /// Every kind means the standard fee; none is ever a discount.
  final String? kind;

  /// The service is down or busy, so the swap goes on at the standard fee.
  bool get serviceDown =>
      kind == 'service_unavailable' ||
      kind == 'rate_limited' ||
      (kind == null && isServiceDown(code));

  /// The relay did not answer.
  static const String unreachable = 'UNREACHABLE';

  /// The engine could not give the wallet's taker key.
  static const String noTakerKey = 'NO_TAKER_KEY';

  /// The relay's answer names another taker key than this wallet's.
  static const String takerKeyMismatch = 'TAKER_KEY_MISMATCH';

  /// The relay's answer has already expired.
  static const String expired = 'EXPIRED';

  /// The relay's answer could not be read.
  static const String badResponse = 'BAD_RESPONSE';

  /// True when the service itself is down or busy (timeout, no answer, a
  /// server error, its AU node unavailable, rate limited). The swap then
  /// goes on at the standard fee. Anything else is a failed verification:
  /// the proof is not valid, and the standard fee applies too.
  ///
  /// Used when the relay's answer gives no [kind]. The codes match the
  /// relay's service_unavailable and rate_limited kinds (tools/au-relay,
  /// src/relay.js).
  static bool isServiceDown(String code) =>
      code == unreachable ||
      _serviceDownCodes.contains(code) ||
      RegExp(r'^HTTP_(5\d\d|429)$').hasMatch(code);

  /// Relay error codes that mean the service is down or busy.
  static const Set<String> _serviceDownCodes = {
    // service_unavailable
    'NODE_UNAVAILABLE',
    'NODE_AUTH_FAILED',
    'NODE_NOT_ON_AU_MAINNET',
    'BUSY',
    'CHAIN_TIP_CHANGED_TRY_AGAIN',
    'SCAN_FAILED',
    // rate_limited
    'RATE_LIMITED',
    'ADDRESS_RATE_LIMITED',
    'ADDRESS_VOUCH_LIMIT',
  };

  /// Shows the error code, for logs and tests.
  @override
  String toString() => 'AuDiscountError($code)';
}

/// Whether the AU discount service answers, and whether it reaches the
/// AurumCoin wallet (the local test service reports this on /health).
enum AuRelayHealth {
  notRunning,
  running,
  nodeConnected,
  nodeAuthFailed,
  nodeNotAnswering,
  nodeWrongChain,
}

/// The service's answer on /health: its state and, when connected, the
/// AurumCoin wallet's block height.
@immutable
class AuRelayStatus {
  const AuRelayStatus(this.health, [this.blocks]);

  final AuRelayHealth health;
  final int? blocks;
}

/// AU held by an address, as the discount service counts it.
@immutable
class AuBalance {
  const AuBalance({
    required this.confirmed,
    required this.waiting,
    required this.meetsMinimum,
    this.blockHeight,
  });

  /// AU with at least 6 confirmations (mined coins 100), as text: "0.0017".
  final String confirmed;

  /// AU that is confirmed but still too new to count.
  final String waiting;

  /// True at 0.001 AU or more.
  final bool meetsMinimum;

  final int? blockHeight;
}

/// A one-time message to sign with the AU wallet.
@immutable
class AuChallenge {
  const AuChallenge({
    required this.id,
    required this.message,
    required this.expiresAt,
  });

  final String id;
  final String message;
  final DateTime expiresAt;
}

/// Talks to the AU balance relay. The relay holds no funds and no keys; it
/// only checks that the address holds AU and signs a short-lived proof.
class AuDiscountService {
  /// Uses [client] (a new [http.Client] by default) and [relayUrl] (default
  /// [autradeRelayUrl], trailing slashes removed).
  AuDiscountService({http.Client? client, String? relayUrl})
    : _client = client ?? http.Client(),
      _base = (relayUrl ?? autradeRelayUrl).replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _base;

  /// The wallet's public key, which the swap engine uses as the taker's
  /// identity. The proof is tied to it.
  ///
  /// Returns the compressed public key in lower-case hex. Throws
  /// [AuDiscountError] with code NO_TAKER_KEY when the engine cannot give one.
  static Future<String> takerKey(KomodoDefiSdk sdk) async {
    try {
      final response = await sdk.client.executeRpc(<String, dynamic>{
        'mmrpc': '2.0',
        'method': 'get_public_key',
        'params': <String, dynamic>{},
      });
      final result = response['result'];
      final key = result is Map ? result['public_key'] : null;
      if (key is String && RegExp(r'^0[23][0-9a-fA-F]{64}$').hasMatch(key)) {
        return key.toLowerCase();
      }
    } catch (_) {
      // Reported below.
    }
    throw const AuDiscountError(AuDiscountError.noTakerKey);
  }

  /// Posts JSON to the relay at [path] and returns the decoded answer.
  ///
  /// Throws [AuDiscountError]: UNREACHABLE when no answer came within
  /// [timeout] (default 30 s), or the relay's error code and kind, or
  /// `HTTP_<status>` when the answer has no code.
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_base$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } catch (_) {
      throw const AuDiscountError(AuDiscountError.unreachable);
    }
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {}
    if (response.statusCode != 200 || json == null) {
      final code = json?['error'];
      final kind = json?['kind'];
      throw AuDiscountError(
        code is String ? code : 'HTTP_${response.statusCode}',
        kind is String ? kind : null,
      );
    }
    return json;
  }

  /// Asks the service whether it runs and reaches the AurumCoin wallet.
  /// Never throws.
  Future<AuRelayStatus> health() async {
    try {
      final response = await _client
          .get(Uri.parse('$_base/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        return const AuRelayStatus(AuRelayHealth.notRunning);
      }
      final json = jsonDecode(response.body);
      if (json is! Map || json['ok'] != true) {
        return const AuRelayStatus(AuRelayHealth.notRunning);
      }
      switch (json['node']) {
        case 'connected':
          final blocks = json['blocks'];
          return AuRelayStatus(
            AuRelayHealth.nodeConnected,
            blocks is num ? blocks.toInt() : null,
          );
        case 'auth_failed':
          return const AuRelayStatus(AuRelayHealth.nodeAuthFailed);
        case 'not_answering':
          return const AuRelayStatus(AuRelayHealth.nodeNotAnswering);
        case 'wrong_chain':
          return const AuRelayStatus(AuRelayHealth.nodeWrongChain);
        default:
          return const AuRelayStatus(AuRelayHealth.running);
      }
    } catch (_) {
      return const AuRelayStatus(AuRelayHealth.notRunning);
    }
  }

  /// Asks the relay for a one-time message for [address] and [takerKey].
  ///
  /// Throws [AuDiscountError] with the relay's code, UNREACHABLE, or
  /// BAD_RESPONSE when the answer lacks a field.
  Future<AuChallenge> createChallenge({
    required String address,
    required String takerKey,
  }) async {
    final json = await _post('/v1/challenge', {
      'address': address.trim(),
      'takerKey': takerKey,
    });
    final id = json['challengeId'];
    final message = json['message'];
    final expiresAt = json['expiresAt'];
    if (id is! String || message is! String || expiresAt is! num) {
      throw const AuDiscountError('BAD_RESPONSE');
    }
    return AuChallenge(
      id: id,
      message: message,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(expiresAt.toInt() * 1000),
    );
  }

  /// Sends the [signature] of challenge [challengeId] and returns the proof
  /// for [address].
  ///
  /// When [takerKey] is given, a proof made for another key is refused.
  /// Throws [AuDiscountError] with the relay's code, UNREACHABLE,
  /// BAD_RESPONSE, TAKER_KEY_MISMATCH or EXPIRED.
  ///
  /// [previousLinkToken] is the token this device got when it last signed
  /// for the same pair: the relay then retires it, so it does not keep a
  /// place another device of the same wallet could use.
  Future<AuDiscountProof> attest({
    required String address,
    required String challengeId,
    required String signature,
    String? takerKey,
    String? previousLinkToken,
    ({String id, String box})? restore,
  }) async {
    final json = await _post('/v1/attest', {
      'challengeId': challengeId,
      'signature': signature.trim(),
      if (previousLinkToken != null) 'previousLinkToken': previousLinkToken,
      if (restore != null) 'restoreId': restore.id,
      if (restore != null) 'restoreBox': restore.box,
    });
    return _proof(address, json, takerKey: takerKey);
  }

  /// A fresh proof for an AU address this trading wallet signed for before,
  /// with no new signature. The relay checks the balance again each time.
  /// Throws [AuDiscountError] with code NOT_LINKED if the pair is unknown.
  /// Gives up after 10 seconds.
  Future<AuDiscountProof> renew({
    required String address,
    required String takerKey,
    String? linkToken,
    ({String id, String box})? restore,
  }) async {
    // A renewal runs in the background while the user trades, so it gives
    // up sooner: the standard fee applies until it answers.
    final json = await _post('/v1/renew', {
      'address': address.trim(),
      'takerKey': takerKey,
      if (linkToken != null) 'linkToken': linkToken,
      if (restore != null) 'restoreId': restore.id,
      if (restore != null) 'restoreBox': restore.box,
    }, timeout: const Duration(seconds: 10));
    return _proof(address, json, takerKey: takerKey);
  }

  /// The links of [takerKey] that the relay keeps a restore entry for with
  /// [restoreId]: each a box (opened with the same wallet's restore key)
  /// and a new link token for this device. Empty when there are none.
  /// Throws [AuDiscountError] with the relay's code, UNREACHABLE or
  /// BAD_RESPONSE. Gives up after 10 seconds.
  Future<List<({String box, String linkToken})>> restore({
    required String takerKey,
    required String restoreId,
  }) async {
    final json = await _post('/v1/restore', {
      'takerKey': takerKey,
      'restoreId': restoreId,
    }, timeout: const Duration(seconds: 10));
    final links = json['links'];
    if (links is! List) {
      throw const AuDiscountError(AuDiscountError.badResponse);
    }
    return [
      for (final l in links)
        if (l is Map && l['box'] is String && l['linkToken'] is String)
          (box: l['box'] as String, linkToken: l['linkToken'] as String),
    ];
  }

  /// The address's AU, read only (no signature, no proof).
  /// Gives up after 15 seconds. Throws [AuDiscountError] with the relay's
  /// code, UNREACHABLE or BAD_RESPONSE.
  Future<AuBalance> balance(String address) async {
    final json = await _post('/v1/balance', {
      'address': address.trim(),
    }, timeout: const Duration(seconds: 15));
    final confirmed = json['confirmed_au'];
    final waiting = json['waiting_au'];
    final meets = json['meets_minimum'];
    if (confirmed is! String || waiting is! String || meets is! bool) {
      throw const AuDiscountError(AuDiscountError.badResponse);
    }
    final check = json['check'];
    return AuBalance(
      confirmed: confirmed,
      waiting: waiting,
      meetsMinimum: meets,
      blockHeight: check is Map && check['block_height'] is num
          ? (check['block_height'] as num).toInt()
          : null,
    );
  }

  /// Removes the link between the AU address and this trading wallet.
  /// Throws [AuDiscountError] with the relay's code or UNREACHABLE.
  Future<void> unlink({
    required String address,
    required String takerKey,
    String? linkToken,
  }) async {
    await _post('/v1/unlink', {
      'address': address.trim(),
      'takerKey': takerKey,
      if (linkToken != null) 'linkToken': linkToken,
    });
  }

  /// Reads the service's attestation. A proof made for another trading
  /// wallet, or one that has already expired, is a failed verification and
  /// is never shown as a discount.
  ///
  /// Throws [AuDiscountError] BAD_RESPONSE, TAKER_KEY_MISMATCH or EXPIRED.
  AuDiscountProof _proof(
    String address,
    Map<String, dynamic> json, {
    String? takerKey,
  }) {
    final attestation = json['attestation'];
    if (attestation is! Map) {
      throw const AuDiscountError(AuDiscountError.badResponse);
    }
    final eligible = attestation['eligible'];
    final expiresAt = attestation['expiresAt'];
    if (eligible is! bool || expiresAt is! num) {
      throw const AuDiscountError(AuDiscountError.badResponse);
    }
    final provedFor = attestation['takerKey'];
    if (takerKey != null &&
        (provedFor is! String ||
            provedFor.toLowerCase() != takerKey.toLowerCase())) {
      throw const AuDiscountError(AuDiscountError.takerKeyMismatch);
    }
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      expiresAt.toInt() * 1000,
    );
    final check = json['check'];
    if (!DateTime.now().isBefore(expiry)) {
      throw const AuDiscountError(AuDiscountError.expired);
    }
    return AuDiscountProof(
      address: address.trim(),
      eligible: eligible,
      expiresAt: expiry,
      waitForConfirmations: json['waitForConfirmations'] == true,
      blockHeight: check is Map && check['block_height'] is num
          ? (check['block_height'] as num).toInt()
          : null,
      sourceMode: check is Map && check['source_mode'] is String
          ? check['source_mode'] as String
          : null,
      attestation: Map<String, dynamic>.from(attestation),
      linkToken:
          json['linkToken'] is String &&
              RegExp(r'^[0-9a-f]{32}$').hasMatch(json['linkToken'] as String)
          ? json['linkToken'] as String
          : null,
      restoreSaved: json['restoreSaved'] == true,
    );
  }
}
