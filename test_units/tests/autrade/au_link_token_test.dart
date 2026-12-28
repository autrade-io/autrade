// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';

const String _address = 'AYq1pT9oTpVq3s7a2y6ZQK9rH2bXcN4mW1';
const String _takerKey =
    '02aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _token = '0123456789abcdef0123456789abcdef';

/// Link tokens (Dec 24 review): the relay hands one out with a signature,
/// and asks for it to renew or unlink, so nobody else can remove a link.
void testAuLinkToken() {
  group('AU link token', () {
    test('the proof carries the token; renew and unlink send it', () async {
      final bodies = <String, Map<String, dynamic>>{};
      final service = AuDiscountService(
        relayUrl: 'https://relay.test',
        client: MockClient((request) async {
          bodies[request.url.path] =
              jsonDecode(request.body) as Map<String, dynamic>;
          if (request.url.path == '/v1/unlink') {
            return http.Response(jsonEncode({'unlinked': true}), 200);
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
              'linkToken': _token,
            }),
            200,
          );
        }),
      );
      final proof = await service.renew(
        address: _address,
        takerKey: _takerKey,
        linkToken: _token,
      );
      expect(proof.linkToken, _token);
      expect(proof.withApplied(true).linkToken, _token);
      expect(bodies['/v1/renew']?['linkToken'], _token);
      await service.unlink(
        address: _address,
        takerKey: _takerKey,
        linkToken: _token,
      );
      expect(bodies['/v1/unlink']?['linkToken'], _token);
    });

    test('a malformed token from the relay is ignored', () async {
      final service = AuDiscountService(
        relayUrl: 'https://relay.test',
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'attestation': {
                'v': 1,
                'takerKey': _takerKey,
                'eligible': true,
                'expiresAt': 4102444800,
              },
              'linkToken': 'not-a-token',
            }),
            200,
          ),
        ),
      );
      final proof = await service.renew(address: _address, takerKey: _takerKey);
      expect(proof.linkToken, isNull);
    });

    test(
      'the link store keeps the token and still reads an older entry',
      () async {
        SharedPreferences.setMockInitialValues({
          'autrade.auLink.old': _address,
        });
        const store = AuLinkStore();
        final old = await store.readLink('old');
        expect(old?.address, _address);
        expect(old?.token, isNull);
        await store.write('new', _address, _token);
        final fresh = await store.readLink('new');
        expect(fresh?.address, _address);
        expect(fresh?.token, _token);
        expect(await store.read('new'), _address);
        await store.remove('new');
        expect(await store.readLink('new'), isNull);
      },
    );

    test('signing again on this device gives back its old token', () async {
      final bodies = <Map<String, dynamic>>[];
      final service = AuDiscountService(
        relayUrl: 'https://relay.test',
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'attestation': {
                'v': 1,
                'takerKey': _takerKey,
                'eligible': true,
                'expiresAt': 4102444800,
              },
              'linked': true,
              'linkToken': _token,
            }),
            200,
          );
        }),
      );
      await service.attest(address: _address, challengeId: 'c', signature: 's');
      expect(bodies.last.containsKey('previousLinkToken'), isFalse);
      await service.attest(
        address: _address,
        challengeId: 'c',
        signature: 's',
        previousLinkToken: 'old-token',
      );
      expect(bodies.last['previousLinkToken'], 'old-token');
    });

    test(
      'only this device\'s own token for the same AU address is given back',
      () async {
        SharedPreferences.setMockInitialValues({});
        const store = AuLinkStore();
        await store.write(_takerKey, _address, _token);
        final keeper = AuDiscountKeeper(store: store);
        expect(await keeper.previousToken(_takerKey, _address), _token);
        expect(
          await keeper.previousToken(
            _takerKey,
            'AOtherAddress1234567890abcdefgh',
          ),
          isNull,
        );
        expect(await keeper.previousToken('02bb', _address), isNull);
      },
    );

    test('both ways of signing give back the old token', () {
      final keeper = File(
        'lib/services/au_discount/au_discount_keeper.dart',
      ).readAsStringSync();
      expect(
        keeper.contains(
          'previousLinkToken: await previousToken(takerKey, signed.address)',
        ),
        isTrue,
      );
      final page = File(
        'lib/views/autrade_info/au_discount_page.dart',
      ).readAsStringSync();
      expect(page.contains('AuDiscountKeeper.instance.previousToken('), isTrue);
    });

    test('a phone shows the wallet name at the top of the wallet screen', () {
      final main = File(
        'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
      ).readAsStringSync();
      final name = main.indexOf(
        'const SliverToBoxAdapter(child: MobileWalletName())',
      );
      expect(name, greaterThan(0));
      expect(main.substring(name - 60, name).contains('if (isMobile)'), isTrue);
      expect(name, lessThan(main.indexOf('AuWalletDiscountCard()')));
      final widget = File(
        'lib/views/wallet/wallet_page/common/mobile_wallet_name.dart',
      ).readAsStringSync();
      expect(widget.contains('currentUser?.walletId.name'), isTrue);
      expect(widget.contains("Key('mobile-wallet-name')"), isTrue);
    });
  });
}
