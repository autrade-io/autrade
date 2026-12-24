import 'dart:convert';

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
  });
}
