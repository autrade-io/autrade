// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_discount/au_restore_key.dart';

// A made-up AU address (valid checksum) and taker key for these tests only.
const String _address = '1BoatSLRHtKNngkdXEeobR76b53LETtpyT';
const String _takerKey =
    '02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _token = '0123456789abcdef0123456789abcdef';
const String _token2 = 'fedcba9876543210fedcba9876543210';

final AuRestoreKey _key = AuRestoreKey.fromSecret(List.filled(32, 7));
final AuRestoreKey _otherKey = AuRestoreKey.fromSecret(List.filled(32, 8));

class _FakeSdk implements KomodoDefiSdk {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A relay that records each call and answers from [restoreLinks] and
/// [renewError].
class _Relay {
  final calls = <String, List<Map<String, dynamic>>>{};
  List<Map<String, String>> restoreLinks = [];
  String? renewError;
  bool restoreSaved = false;

  List<String> get order => [for (final e in log) e];
  final log = <String>[];

  http.Client get client => MockClient((request) async {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final path = request.url.path;
    calls.putIfAbsent(path, () => []).add(body);
    log.add(path);
    if (path == '/v1/restore') {
      return http.Response(jsonEncode({'links': restoreLinks}), 200);
    }
    if (renewError != null) {
      return http.Response(
        jsonEncode({'error': renewError, 'kind': 'verification_failed'}),
        404,
      );
    }
    return http.Response(
      jsonEncode({
        'attestation': {
          'v': 1,
          'takerKey': _takerKey,
          'eligible': true,
          'expiresAt': 4102444800,
        },
        'linked': true,
        if (restoreSaved && body.containsKey('restoreId')) 'restoreSaved': true,
      }),
      200,
    );
  });
}

AuDiscountKeeper _keeper(_Relay relay, {AuRestoreKey? key}) => AuDiscountKeeper(
  service: AuDiscountService(
    relayUrl: 'https://relay.test',
    client: relay.client,
  ),
  store: const AuLinkStore(),
  engine: (sdk, attestation) async => attestation != null,
  takerKeyOf: (sdk) async => _takerKey,
  restoreKeyOf: (sdk) async => key,
);

/// Restoring the AU discount on a wallet restored from its recovery phrase
/// on a new device (Dec 27).
void testAuRestore() {
  group('AU discount restore', () {
    setUp(() => auDiscountProof.value = null);
    tearDown(() => auDiscountProof.value = null);
    test(
      'the restore id is the same for the same wallet and differs otherwise',
      () {
        final again = AuRestoreKey.fromSecret(List.filled(32, 7));
        expect(again.id, _key.id);
        expect(_key.id, matches(RegExp(r'^[0-9a-f]{64}$')));
        expect(_otherKey.id, isNot(_key.id));
        expect(
          () => AuRestoreKey.fromSecret(List.filled(31, 7)),
          throwsArgumentError,
        );
      },
    );

    test(
      'only the same wallet opens the box, and a changed box opens for nobody',
      () {
        final box = _key.seal(_address);
        expect(
          box,
          matches(RegExp(r'^[A-Za-z0-9+/]{40,256}={0,2}$')),
          reason: 'the relay accepts this box',
        );
        expect(box.contains(_address), isFalse);
        expect(_key.open(box), _address);
        expect(
          AuRestoreKey.fromSecret(List.filled(32, 7)).open(box),
          _address,
          reason: 'another device of the same wallet',
        );
        expect(_otherKey.open(box), isNull);
        final raw = base64.decode(box)..[20] ^= 1;
        expect(_key.open(base64.encode(raw)), isNull);
        expect(_key.open('not a box'), isNull);
        expect(
          _key.seal(_address),
          isNot(box),
          reason: 'a new nonce each time',
        );
      },
    );

    test(
      'a device with no link gets it back on sign-in and renews at once',
      () async {
        SharedPreferences.setMockInitialValues({});
        final relay = _Relay()
          ..restoreLinks = [
            {'box': _key.seal(_address), 'linkToken': _token},
          ];
        final keeper = _keeper(relay, key: _key);
        await keeper.refresh(_FakeSdk(), force: true);
        expect(relay.order, ['/v1/restore', '/v1/renew']);
        expect(relay.calls['/v1/restore']!.single, {
          'takerKey': _takerKey,
          'restoreId': _key.id,
        });
        expect(relay.calls['/v1/renew']!.single['linkToken'], _token);
        expect(relay.calls['/v1/renew']!.single['address'], _address);
        expect(keeper.linkedAddress.value, _address);
        expect(auDiscountProof.value?.discountAt(DateTime.now()), isTrue);
        final link = await const AuLinkStore().readLink(_takerKey);
        expect(link?.address, _address);
        expect(link?.token, _token);
      },
    );

    test(
      'a phone restored before this update gets the discount on reopening',
      () async {
        // The phone already holds the wallet but no link: same as above, on
        // any sign-in, not only right after restoring the wallet.
        SharedPreferences.setMockInitialValues({'unrelated.key': 'x'});
        final relay = _Relay()
          ..restoreLinks = [
            {'box': _key.seal(_address), 'linkToken': _token2},
          ];
        final keeper = _keeper(relay, key: _key);
        await keeper.refresh(_FakeSdk(), force: true);
        expect(auDiscountProof.value?.discountAt(DateTime.now()), isTrue);
      },
    );

    test('nothing to restore yet: asks again on a later sign-in', () async {
      SharedPreferences.setMockInitialValues({});
      final relay = _Relay();
      final keeper = _keeper(relay, key: _key);
      await keeper.refresh(_FakeSdk(), force: true);
      expect(relay.order, ['/v1/restore']);
      expect(keeper.linkedAddress.value, isNull);
      // Within a short while it does not ask again ...
      await keeper.refresh(_FakeSdk(), force: true);
      expect(relay.order, ['/v1/restore']);
      // ... and a new session (sign-in) asks again.
      relay.restoreLinks = [
        {'box': _key.seal(_address), 'linkToken': _token},
      ];
      final later = _keeper(relay, key: _key);
      await later.refresh(_FakeSdk(), force: true);
      expect(later.linkedAddress.value, _address);
    });

    test('a box of another wallet is not used', () async {
      SharedPreferences.setMockInitialValues({});
      final relay = _Relay()
        ..restoreLinks = [
          {'box': _otherKey.seal(_address), 'linkToken': _token},
        ];
      final keeper = _keeper(relay, key: _key);
      await keeper.refresh(_FakeSdk(), force: true);
      expect(relay.order, ['/v1/restore']);
      expect(keeper.linkedAddress.value, isNull);
      expect(await const AuLinkStore().readLink(_takerKey), isNull);
    });

    test('a wallet with no restore key (not HD) never asks', () async {
      SharedPreferences.setMockInitialValues({});
      final relay = _Relay();
      await _keeper(relay).refresh(_FakeSdk(), force: true);
      expect(relay.order, isEmpty);
    });

    test(
      'a device that lost its place does not take one back by itself',
      () async {
        SharedPreferences.setMockInitialValues({
          'autrade.auLink.$_takerKey': jsonEncode({'a': _address, 't': _token}),
        });
        final relay = _Relay()..renewError = 'NOT_LINKED';
        final keeper = _keeper(relay, key: _key);
        await keeper.refresh(_FakeSdk(), force: true);
        expect(await const AuLinkStore().readLink(_takerKey), isNull);
        expect(await const AuLinkStore().restoreOff(_takerKey), isTrue);
        relay
          ..renewError = null
          ..restoreLinks = [
            {'box': _key.seal(_address), 'linkToken': _token2},
          ];
        final later = _keeper(relay, key: _key);
        await later.refresh(_FakeSdk(), force: true);
        expect(
          relay.calls['/v1/restore'],
          isNull,
          reason: 'four devices must not push each other out',
        );
        expect(later.linkedAddress.value, isNull);
      },
    );

    test(
      'a device holding the link sends the restore entry until it is stored',
      () async {
        SharedPreferences.setMockInitialValues({
          'autrade.auLink.$_takerKey': jsonEncode({'a': _address, 't': _token}),
        });
        final relay = _Relay()..restoreSaved = true;
        final keeper = _keeper(relay, key: _key);
        await keeper.refresh(_FakeSdk(), force: true);
        final first = relay.calls['/v1/renew']!.single;
        expect(first['restoreId'], _key.id);
        expect(_key.open(first['restoreBox'] as String), _address);
        expect(await const AuLinkStore().restoreSavedFor(_takerKey), _address);
        await keeper.refresh(_FakeSdk(), force: true);
        final second = relay.calls['/v1/renew']!.last;
        expect(second.containsKey('restoreId'), isFalse);
        expect(second.containsKey('restoreBox'), isFalse);
      },
    );

    test('a relay that cannot be reached leaves the standard fee', () async {
      SharedPreferences.setMockInitialValues({});
      final keeper = AuDiscountKeeper(
        service: AuDiscountService(
          relayUrl: 'https://relay.test',
          client: MockClient((_) async => throw http.ClientException('down')),
        ),
        store: const AuLinkStore(),
        engine: (sdk, attestation) async => attestation != null,
        takerKeyOf: (sdk) async => _takerKey,
        restoreKeyOf: (sdk) async => _key,
      );
      await keeper.refresh(_FakeSdk(), force: true);
      expect(keeper.linkedAddress.value, isNull);
      expect(auDiscountProof.value, isNull);
      expect(await const AuLinkStore().restoreOff(_takerKey), isFalse);
    });

    test(
      'a new signature and the in-app AU signature both send the restore entry',
      () {
        final page = File(
          'lib/views/autrade_info/au_discount_page.dart',
        ).readAsStringSync();
        expect(page.contains('AuDiscountKeeper.instance.restoreFor('), isTrue);
        expect(page.contains('restore: restore,'), isTrue);
        expect(page.contains('restoreSent: restore != null'), isTrue);
        final keeper = File(
          'lib/services/au_discount/au_discount_keeper.dart',
        ).readAsStringSync();
        expect(
          keeper.contains(
            'final restore = await restoreFor(sdk, signed.address);',
          ),
          isTrue,
        );
        expect(keeper.contains('restoreSent: restore != null'), isTrue);
        // Unlinking here keeps this device from restoring by itself.
        final unlink = keeper.substring(keeper.indexOf('Future<void> unlink('));
        expect(unlink.contains('setRestoreOff(takerKey, true)'), isTrue);
      },
    );
  });
}
