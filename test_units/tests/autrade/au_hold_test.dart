// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:komodo_coins/src/startup/autrade_hold_only_coins.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_message_signer.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/services/au_hold/au_sale_service.dart';
import 'package:web_dex/services/feedback/providers/autrade_report_provider.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void testAuHold() {
  group('AU hold-only address', () {
    test('known key: secret 1 gives the well-known address', () {
      expect(
        AuMessageSigner.addressFromWif(
          'KwDiBf89QgGbjEhKnhXJuH7LrciVrZi3qYjgd9M7rFU73sVHnoWn',
        ),
        '1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH',
      );
    });

    test('same signature as the relay\'s JavaScript library (RFC 6979)', () {
      // Made with @noble/curves in tools/au-relay for this throwaway key
      // (sha256 of "autrade test key"); deterministic, low S.
      const wif = 'L5SCorok1nhb4gQ9qXC9aESpdDQotUVbS9f2aR3sZzdVCdbzcK4j';
      const message = 'AuTrade.io fee discount proof v1 | test';
      expect(
        AuMessageSigner.addressFromWif(wif),
        '15fg4Kj5RNS8RoUnecYFEFp7FAL1SVFVMV',
      );
      final sig = AuMessageSigner.sign(wif, message);
      expect(
        sig,
        'H/wjCGBjITA0/8/B7wvEnHAHJHkgsFZLu3CGOdWotnNcF764yKwR/ViEy2hSRlRY0lu42jLFnVPtmCnbD0IzeT4=',
      );
      expect(
        AuMessageSigner.verify(
          '15fg4Kj5RNS8RoUnecYFEFp7FAL1SVFVMV',
          sig,
          message,
        ),
        isTrue,
      );
      expect(
        AuMessageSigner.verify(
          '15fg4Kj5RNS8RoUnecYFEFp7FAL1SVFVMV',
          sig,
          '$message!',
        ),
        isFalse,
      );
    });

    test('vectors from the AurumCoin v32 wallet\'s own tests verify', () {
      expect(
        AuMessageSigner.verify(
          '15CRxFdyRpGZLW9w8HnHvVduizdL5jKNbs',
          'IPojfrX2dfPnH26UegfbGQQLrdK844DlHq5157/P6h57WyuS/Qsl+h/WSVGDF4MUi4rWSswW38oimDYfNNUBUOk=',
          'Trust no one',
        ),
        isTrue,
      );
      expect(
        AuMessageSigner.verify(
          '11canuhp9X2NocwCq7xNrQYTmUgZAnLK3',
          'IIcaIENoYW5jZWxsb3Igb24gYnJpbmsgb2Ygc2Vjb25kIGJhaWxvdXQgZm9yIGJhbmtzIAaHRtbCeDZINyavx14=',
          'Trust me',
        ),
        isTrue,
      );
      expect(
        AuMessageSigner.verify(
          '15CRxFdyRpGZLW9w8HnHvVduizdL5jKNbs',
          'AAAA',
          'x',
        ),
        isFalse,
      );
    });

    test('address checks: P2PKH version 0 only, checksum checked', () {
      expect(
        AuMessageSigner.isAuAddress('1BoatSLRHtKNngkdXEeobR76b53LETtpyT'),
        isTrue,
      );
      expect(
        AuMessageSigner.isAuAddress('1BoatSLRHtKNngkdXEeobR76b53LETtpyU'),
        isFalse,
      );
      expect(
        AuMessageSigner.isAuAddress('3J98t1WpEZ73CNmQviecrnyiWrnqRhWNLy'),
        isFalse,
      );
      expect(() => AuMessageSigner.decodeWif('nope'), throwsFormatException);
    });

    test('the engine-only AU config can never trade', () {
      final au = autradeHoldOnlyCoins.single;
      expect(au['coin'], 'AU');
      expect(au['wallet_only'], isTrue);
      expect(au.containsKey('mm2'), isFalse);
      expect(au['pubtype'], 0);
      expect(au['wiftype'], 128);
      expect(au['derivation_path'], "m/44'/7979'");
      expect(au.containsKey('electrum'), isFalse);
    });

    test('balance reads the relay answer', () async {
      late http.Request sent;
      final service = AuDiscountService(
        client: MockClient((r) async {
          sent = r;
          return _json({
            'address': '1BoatSLRHtKNngkdXEeobR76b53LETtpyT',
            'confirmed_au': '0.0017',
            'waiting_au': '0',
            'meets_minimum': true,
            'minimum_au': '0.001',
            'check': {'block_height': 1351095},
          });
        }),
        relayUrl: 'http://127.0.0.1:8787',
      );
      final b = await service.balance('1BoatSLRHtKNngkdXEeobR76b53LETtpyT');
      expect(sent.url.path, '/v1/balance');
      expect(b.confirmed, '0.0017');
      expect(b.meetsMinimum, isTrue);
      expect(b.blockHeight, 1351095);
    });

    test('sale service: status, closed offer, order and errors', () async {
      final order = {
        'orderId': 'ord_011b917b82c35665dac443e9',
        'state': 'awaiting_payment',
        'auAddress': '1BoatSLRHtKNngkdXEeobR76b53LETtpyT',
        'pay': {
          'btc_address': 'tb1q6rz28mcfaxtmd6v789l9rrlrusdprr9pqcpvkl',
          'btc_amount': '0.00100000',
          'uri':
              'bitcoin:tb1q6rz28mcfaxtmd6v789l9rrlrusdprr9pqcpvkl?amount=0.00100000',
        },
        'get': {'au_amount': '0.001'},
        'expiresAt': 1800000000,
        'received_btc': '0.00000000',
      };
      final service = AuSaleService(
        client: MockClient((r) async {
          if (r.url.path == '/v1/sale') {
            return _json({
              'open': false,
              'offer': {'pay_btc': '0.00100000', 'get_au': '0.001'},
              'rules': {'btc_confirmations': 2, 'order_minutes': 60},
              'network': 'test',
            });
          }
          if (r.method == 'POST') {
            final body = jsonDecode(r.body) as Map;
            if (body['auAddress'] == 'used') {
              return _json({'error': 'ALREADY_USED'}, 409);
            }
            return _json(order);
          }
          return _json({...order, 'state': 'delivered', 'auTxid': 'ab' * 32});
        }),
        saleUrl: 'http://127.0.0.1:8788/',
        pageHost: 'localhost',
      );
      final s = await service.status();
      expect(s!.open, isFalse);
      expect(s.testNetwork, isTrue);
      expect(s.btcConfirmations, 2);
      final o = await service.createOrder('1BoatSLRHtKNngkdXEeobR76b53LETtpyT');
      expect(o.btcAmount, '0.00100000');
      expect(o.finished, isFalse);
      final later = await service.order(o.id);
      expect(later.state, 'delivered');
      expect(later.finished, isTrue);
      try {
        await service.createOrder('used');
        fail('expected an error');
      } on AuSaleError catch (e) {
        expect(e.code, 'ALREADY_USED');
      }
      final down = AuSaleService(
        client: MockClient((_) async => throw Exception('down')),
        saleUrl: 'https://sale.example',
        pageHost: 'test.autrade.io',
      );
      expect(await down.status(), isNull);
    });

    test('a hosted page never asks a sale service on this computer', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return _json({'open': true});
      });
      // No sale service set (the default): closed, nothing asked.
      final none = AuSaleService(client: client, pageHost: 'test.autrade.io');
      expect(none.enabled, isFalse);
      final s = await none.status();
      expect(s!.open, isFalse);
      expect(s.testNetwork, isFalse);
      try {
        await none.createOrder('1BoatSLRHtKNngkdXEeobR76b53LETtpyT');
        fail('expected an error');
      } on AuSaleError catch (e) {
        expect(e.code, 'SALE_NOT_OPEN');
      }
      // A local service from a page on the internet: closed, nothing asked.
      for (final url in [
        'http://127.0.0.1:8788',
        'http://localhost:8788',
        'http://192.168.1.5:8788',
        'http://10.0.0.2',
        'http://172.20.0.1',
        'http://[::1]:8788',
      ]) {
        final svc = AuSaleService(
          client: client,
          saleUrl: url,
          pageHost: 'autrade.io',
        );
        expect(svc.enabled, isFalse, reason: url);
        expect((await svc.status())!.open, isFalse, reason: url);
      }
      expect(calls, 0);
      // The same local service from a page on this computer is asked.
      final local = AuSaleService(
        client: client,
        saleUrl: 'http://127.0.0.1:8788',
        pageHost: 'localhost',
      );
      expect(local.enabled, isTrue);
      expect((await local.status())!.open, isTrue);
      expect(calls, 1);
      // A public https service is asked from anywhere.
      expect(
        saleServiceUsable('https://sale.autrade.io', 'autrade.io'),
        isTrue,
      );
      expect(saleServiceUsable('ftp://sale.autrade.io', 'autrade.io'), isFalse);
      expect(isLocalNetworkHost('172.32.0.1'), isFalse);
      expect(isLocalNetworkHost('relay.autrade.io'), isFalse);
      expect(isLocalNetworkHost('169.254.1.1'), isTrue);
      expect(isLocalNetworkHost('fd00::1'), isTrue);
    });

    test('the web build has no local network address by default', () {
      expect(autradeSaleUrl, isEmpty);
      expect(isLocalNetworkHost(Uri.parse(autradeRelayUrl).host), isFalse);
      expect(Uri.parse(autradeRelayUrl).scheme, 'https');
      expect(
        isLocalNetworkHost(
          Uri.parse(AutradeReportProvider.defaultEndpoint).host,
        ),
        isFalse,
      );
    });
  });
}
