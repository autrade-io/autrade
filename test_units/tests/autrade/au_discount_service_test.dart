import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/views/autrade_info/au_discount_page.dart';

const String _address = 'AYq1pT9oTpVq3s7a2y6ZQK9rH2bXcN4mW1';
const String _takerKey =
    '02efefefefefefefefefefefefefefefefefefefefefefefefefefefefefefefef';

AuDiscountService _service(
  Future<http.Response> Function(http.Request request) handler,
) => AuDiscountService(
  client: MockClient(handler),
  relayUrl: 'http://127.0.0.1:8787/',
);

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

Future<String> _codeOf(Future<Object?> future) async {
  try {
    await future;
  } on AuDiscountError catch (e) {
    return e.code;
  }
  return 'no error';
}

void testAuDiscountService() {
  group('AuDiscountService', () {
    test('asks for a challenge with the address and taker key', () async {
      late http.Request sent;
      final service = _service((request) async {
        sent = request;
        return _json({
          'challengeId': 'c1',
          'message': 'AuTrade.io fee discount proof v1',
          'expiresAt': 1800000000,
        });
      });
      final challenge = await service.createChallenge(
        address: '  $_address ',
        takerKey: _takerKey,
      );
      expect(sent.url.toString(), 'http://127.0.0.1:8787/v1/challenge');
      expect(jsonDecode(sent.body), {
        'address': _address,
        'takerKey': _takerKey,
      });
      expect(challenge.id, 'c1');
      expect(
        challenge.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000),
      );
    });

    test('reads an eligible proof', () async {
      final service = _service(
        (request) async => _json({
          'attestation': {'v': 1, 'eligible': true, 'expiresAt': 1800000600},
        }),
      );
      final proof = await service.attest(
        address: _address,
        challengeId: 'c1',
        signature: ' sig ',
      );
      expect(proof.eligible, isTrue);
      expect(proof.waitForConfirmations, isFalse);
      expect(proof.address, _address);
      expect(
        proof.isValidAt(DateTime.fromMillisecondsSinceEpoch(1800000599 * 1000)),
        isTrue,
      );
      expect(
        proof.isValidAt(DateTime.fromMillisecondsSinceEpoch(1800000600 * 1000)),
        isFalse,
      );
    });

    test('reads a proof that waits for confirmations', () async {
      final service = _service(
        (request) async => _json({
          'attestation': {'v': 1, 'eligible': false, 'expiresAt': 1800000600},
          'waitForConfirmations': true,
        }),
      );
      final proof = await service.attest(
        address: _address,
        challengeId: 'c1',
        signature: 'sig',
      );
      expect(proof.eligible, isFalse);
      expect(proof.waitForConfirmations, isTrue);
    });

    test('passes on the relay error code', () async {
      final service = _service(
        (request) async => _json({'error': 'ADDRESS_VOUCH_LIMIT'}, 429),
      );
      expect(
        await _codeOf(
          service.attest(address: _address, challengeId: 'c', signature: 's'),
        ),
        'ADDRESS_VOUCH_LIMIT',
      );
    });

    test('reports an unreachable relay', () async {
      final service = _service(
        (request) async => throw http.ClientException('refused'),
      );
      expect(
        await _codeOf(
          service.createChallenge(address: _address, takerKey: _takerKey),
        ),
        AuDiscountError.unreachable,
      );
    });

    test('rejects an answer it cannot read', () async {
      final service = _service((request) async => _json({'attestation': 1}));
      expect(
        await _codeOf(
          service.attest(address: _address, challengeId: 'c', signature: 's'),
        ),
        'BAD_RESPONSE',
      );
      final html = _service((request) async => http.Response('<html>', 500));
      expect(
        await _codeOf(
          html.createChallenge(address: _address, takerKey: _takerKey),
        ),
        'HTTP_500',
      );
    });
    test('reads the service status', () async {
      Future<AuRelayStatus> status(http.Response r) =>
          _service((request) async => r).health();
      final ok = await status(
        _json({'ok': true, 'node': 'connected', 'blocks': 1200}),
      );
      expect(ok.health, AuRelayHealth.nodeConnected);
      expect(ok.blocks, 1200);
      expect(
        (await status(_json({'ok': true, 'node': 'auth_failed'}))).health,
        AuRelayHealth.nodeAuthFailed,
      );
      expect(
        (await status(_json({'ok': true, 'node': 'not_answering'}))).health,
        AuRelayHealth.nodeNotAnswering,
      );
      expect((await status(_json({'ok': true}))).health, AuRelayHealth.running);
      final down = await _service(
        (request) async => throw http.ClientException('refused'),
      ).health();
      expect(down.health, AuRelayHealth.notRunning);
    });

    test('club text has one place for the wallet link in every language', () {
      for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final json =
            jsonDecode(
                  File('assets/translations/$lang.json').readAsStringSync(),
                )
                as Map<String, dynamic>;
        final text = json['auiAuClubText'] as String;
        expect('{}'.allMatches(text).length, 1, reason: lang);
        expect(text, contains('0.001'), reason: lang);
      }
    });
    test('shortens a long address in the middle', () {
      expect(shortenMiddle(_address), 'AYq1pT9o…bXcN4mW1');
      expect(shortenMiddle('short'), 'short');
    });
    test('the AU rule is stated the same everywhere', () {
      final fees =
          jsonDecode(File('web/fees/fees.json').readAsStringSync())
              as Map<String, dynamic>;
      final d = fees['discount'] as Map<String, dynamic>;
      expect(d['min_au'], '0.001');
      expect(d['min_confirmations'], 6);
      expect(d['min_confirmations_mined_coins'], 100);
      expect(d['challenge_lifetime_seconds'], 300);
      expect(d['attestation_lifetime_seconds'], 600);
      expect(d['max_taker_keys_per_au_address_per_24h'], auVouchLimitPerDay);
      final relay = File(
        'tools/au-relay/src/relay.js',
      ).readAsStringSync().replaceAll(' ', '');
      expect(relay, contains('minAu:"0.001"'));
      expect(relay, contains('minConfirmations:6'));
      expect(relay, contains('coinbaseMaturity:100'));
      expect(relay, contains('challengeTtlSec:300'));
      expect(relay, contains('attestationTtlSec:600'));
      expect(
        relay,
        contains('maxTakerKeysPerAddressPerDay:$auVouchLimitPerDay'),
      );
      final texts = <String>[
        File('web/llms.txt').readAsStringSync(),
        File('web/fees/index.html').readAsStringSync(),
        File('tools/au-relay/README.md').readAsStringSync(),
        File('web/fees/relay-keys.json').readAsStringSync(),
      ];
      for (final t in texts) {
        expect(t, contains('0.001 AU'));
        expect(t, contains('6'));
        expect(t, contains('100'));
        expect(t, contains('3 new taker keys'));
        expect(t, contains('no new signature'));
      }
      final en =
          jsonDecode(File('assets/translations/en.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(en['auiAuLimit'], contains('24 hours'));
      expect(en['auiAuLimit'], contains('10 minutes'));
      expect(en['auiAuMessageExpires'], contains('5 minutes'));
      expect(en['auiAuRecent'], contains('6 confirmations'));
      expect(en['auiAuRecent'], contains('100'));
    });
    test('renews and unlinks a linked pair', () async {
      final calls = <String>[];
      final service = _service((request) async {
        calls.add(request.url.path);
        if (request.url.path == '/v1/unlink') return _json({'unlinked': true});
        return _json({
          'attestation': {'v': 1, 'eligible': true, 'expiresAt': 1800000600},
          'linked': true,
        });
      });
      final proof = await service.renew(address: _address, takerKey: _takerKey);
      expect(proof.eligible, isTrue);
      await service.unlink(address: _address, takerKey: _takerKey);
      expect(calls, ['/v1/renew', '/v1/unlink']);
      final notLinked = _service(
        (request) async => _json({'error': 'NOT_LINKED'}, 404),
      );
      expect(
        await _codeOf(notLinked.renew(address: _address, takerKey: _takerKey)),
        'NOT_LINKED',
      );
    });
    testWidgets('a verified discount shows in gold, nothing gold otherwise', (
      tester,
    ) async {
      Future<void> pump() => tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: AuDiscountStatus()),
          ),
        ),
      );
      auDiscountProof.value = null;
      await pump();
      expect(find.byKey(const Key('au-discount-holding-gold')), findsNothing);
      expect(find.byKey(const Key('au-discount-rate-gold')), findsNothing);

      auDiscountProof.value = AuDiscountProof(
        address: _address,
        eligible: true,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      await pump();
      expect(find.byKey(const Key('au-discount-holding-gold')), findsOneWidget);
      expect(find.byKey(const Key('au-discount-rate-gold')), findsOneWidget);

      auDiscountProof.value = AuDiscountProof(
        address: _address,
        eligible: false,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      await pump();
      expect(find.byKey(const Key('au-discount-rate-gold')), findsNothing);
      auDiscountProof.value = null;
    });
  });
}
