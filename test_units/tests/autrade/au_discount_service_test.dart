// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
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
          'attestation': {
            'v': 1,
            'takerKey': _takerKey,
            'eligible': true,
            'expiresAt': 4102444800,
          },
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
        proof.isValidAt(DateTime.fromMillisecondsSinceEpoch(4102444799 * 1000)),
        isTrue,
      );
      expect(
        proof.isValidAt(DateTime.fromMillisecondsSinceEpoch(4102444800 * 1000)),
        isFalse,
      );
    });

    test('reads a proof that waits for confirmations', () async {
      final service = _service(
        (request) async => _json({
          'attestation': {
            'v': 1,
            'takerKey': _takerKey,
            'eligible': false,
            'expiresAt': 4102444800,
          },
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
          'attestation': {
            'v': 1,
            'takerKey': _takerKey,
            'eligible': true,
            'expiresAt': 4102444800,
          },
          'linked': true,
        });
      });
      final proof = await service.renew(address: _address, takerKey: _takerKey);
      expect(proof.eligible, isTrue);
      // The raw attestation is kept for the swap engine. Until the engine
      // accepts it, the proof is not a discount.
      expect(proof.attestation?['takerKey'], _takerKey);
      expect(proof.applied, isFalse);
      expect(proof.discountAt(DateTime.now()), isFalse);
      expect(proof.withApplied(true).discountAt(DateTime.now()), isTrue);
      expect(proof.withApplied(true).address, proof.address);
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
    test('fail-open: an outage is told apart from a failed check', () async {
      for (final code in [
        AuDiscountError.unreachable,
        'HTTP_500',
        'HTTP_503',
        'HTTP_429',
        'NODE_UNAVAILABLE',
        'NODE_AUTH_FAILED',
        'NODE_NOT_ON_AU_MAINNET',
        'CHAIN_TIP_CHANGED_TRY_AGAIN',
        'SCAN_FAILED',
        'RATE_LIMITED',
        'ADDRESS_RATE_LIMITED',
        'ADDRESS_VOUCH_LIMIT',
        'BUSY',
      ]) {
        expect(AuDiscountError.isServiceDown(code), isTrue, reason: code);
      }
      for (final code in [
        'INVALID_SIGNATURE',
        AuDiscountError.expired,
        AuDiscountError.takerKeyMismatch,
        AuDiscountError.badResponse,
        'NOT_LINKED',
      ]) {
        expect(AuDiscountError.isServiceDown(code), isFalse, reason: code);
      }
      final down = _service((request) async => http.Response('oops', 503));
      expect(
        await _codeOf(down.renew(address: _address, takerKey: _takerKey)),
        'HTTP_503',
      );
      final hangs = AuDiscountService(
        client: MockClient((request) async => throw const SocketException('x')),
        relayUrl: 'http://127.0.0.1:8787',
      );
      expect(
        await _codeOf(hangs.renew(address: _address, takerKey: _takerKey)),
        AuDiscountError.unreachable,
      );
    });

    test('reads the relay error kind and the check details', () async {
      Future<AuDiscountError> errorOf(
        int status,
        Map<String, Object> body,
      ) async {
        try {
          await _service(
            (request) async => _json(body, status),
          ).renew(address: _address, takerKey: _takerKey);
        } on AuDiscountError catch (e) {
          return e;
        }
        throw StateError('no error');
      }

      final wrong = await errorOf(400, {
        'error': 'INVALID_SIGNATURE',
        'kind': 'verification_failed',
        'retryable': false,
        'fallback': 'standard_fee',
      });
      expect(wrong.kind, 'verification_failed');
      expect(wrong.serviceDown, isFalse);
      final down = await errorOf(503, {
        'error': 'NODE_UNAVAILABLE',
        'kind': 'service_unavailable',
        'retryable': true,
        'fallback': 'standard_fee',
      });
      expect(down.serviceDown, isTrue);
      final limited = await errorOf(429, {
        'error': 'ADDRESS_VOUCH_LIMIT',
        'kind': 'rate_limited',
        'retryable': true,
        'fallback': 'standard_fee',
      });
      expect(limited.serviceDown, isTrue);
      final proof = await _service(
        (request) async => _json({
          'attestation': {
            'v': 1,
            'takerKey': _takerKey,
            'eligible': true,
            'expiresAt': 4102444800,
          },
          'result': 'eligible',
          'check': {'block_height': 1350123, 'source_mode': 'full_scan'},
        }),
      ).renew(address: _address, takerKey: _takerKey);
      expect(proof.blockHeight, 1350123);
      expect(proof.sourceMode, 'full_scan');
    });

    test(
      'a proof for another trading key or an expired one never counts',
      () async {
        final other = _service(
          (request) async => _json({
            'attestation': {
              'v': 1,
              'takerKey': '03${'ab' * 32}',
              'eligible': true,
              'expiresAt': 4102444800,
            },
          }),
        );
        expect(
          await _codeOf(other.renew(address: _address, takerKey: _takerKey)),
          AuDiscountError.takerKeyMismatch,
        );
        expect(
          await _codeOf(
            other.attest(
              address: _address,
              challengeId: 'c1',
              signature: 's',
              takerKey: _takerKey,
            ),
          ),
          AuDiscountError.takerKeyMismatch,
        );
        final expired = _service(
          (request) async => _json({
            'attestation': {
              'v': 1,
              'takerKey': _takerKey,
              'eligible': true,
              'expiresAt': 1000000000,
            },
          }),
        );
        expect(
          await _codeOf(expired.renew(address: _address, takerKey: _takerKey)),
          AuDiscountError.expired,
        );
      },
    );

    test('the swap line and screens explain the outcome', () {
      final src = File(
        'lib/views/dex/simple/form/taker/taker_fee_tiers.dart',
      ).readAsStringSync();
      expect(src, contains('keeper.lastIssueWasOutage'));
      expect(src, contains('auiAuSwapNotVerified'));
      for (final locale in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(
                  File('assets/translations/$locale.json').readAsStringSync(),
                )
                as Map<String, dynamic>;
        for (final key in [
          'auiAuSwapUnchecked',
          'auiAuSwapNotVerified',
          'auiAuErrNotVerified',
          'auiAuOptionalNote',
        ]) {
          expect(
            RegExp(r'0[.,]').hasMatch(map[key] as String),
            isTrue,
            reason: '$locale $key',
          );
        }
      }
      final en =
          jsonDecode(File('assets/translations/en.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(en['auiAuOptionalNote'], contains('optional'));
      expect(en['auiAuOptionalNote'], contains('0.001 AU'));
      expect(en['auiAuSwapUnchecked'], contains('0.10%'));
      for (final path in [
        'lib/views/autrade_info/au_discount_page.dart',
        'lib/views/autrade_info/fees_info_page.dart',
        'lib/views/autrade_info/agents_info_page.dart',
      ]) {
        expect(
          File(path).readAsStringSync(),
          contains('auiAuOptionalNote'),
          reason: path,
        );
      }
      for (final path in [
        'web/llms.txt',
        'web/fees/index.html',
        'web/agents/index.html',
      ]) {
        expect(
          File(path).readAsStringSync(),
          contains('The 0.05% discount is optional.'),
          reason: path,
        );
      }
      expect(
        File('docs/AUTRADE.md').readAsStringSync(),
        contains('## Test plan once the servers are up'),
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
        applied: true,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      await pump();
      expect(find.byKey(const Key('au-discount-holding-gold')), findsOneWidget);
      expect(find.byKey(const Key('au-discount-rate-gold')), findsOneWidget);

      // The relay verified it, but the engine did not accept it: 0.10%.
      auDiscountProof.value = AuDiscountProof(
        address: _address,
        eligible: true,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      await pump();
      expect(find.byKey(const Key('au-discount-rate-gold')), findsNothing);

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
