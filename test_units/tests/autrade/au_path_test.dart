// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_coins/src/startup/autrade_hold_only_coins.dart';
import 'package:pointycastle/export.dart';
import 'package:web_dex/services/au_hold/au_message_signer.dart';

// A small BIP39 seed and BIP32 derivation, only for these tests, to check
// that the wallet's AU key is none of the same recovery phrase's Bitcoin
// keys. The app itself gets the key from the swap engine.

final ECDomainParameters _curve = ECCurve_secp256k1();
const int _hardened = 0x80000000;

Uint8List _hmac512(List<int> key, List<int> data) {
  final mac = HMac(SHA512Digest(), 128)
    ..init(KeyParameter(Uint8List.fromList(key)));
  return mac.process(Uint8List.fromList(data));
}

Uint8List _seed(String mnemonic) {
  final derivator = PBKDF2KeyDerivator(HMac(SHA512Digest(), 128))
    ..init(
      Pbkdf2Parameters(Uint8List.fromList(utf8.encode('mnemonic')), 2048, 64),
    );
  return derivator.process(Uint8List.fromList(utf8.encode(mnemonic)));
}

BigInt _int(List<int> b) =>
    b.fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x));

Uint8List _bytes32(BigInt v) {
  final out = Uint8List(32);
  for (var i = 31; i >= 0; i--) {
    out[i] = (v & BigInt.from(0xff)).toInt();
    v = v >> 8;
  }
  return out;
}

List<int> _ser32(int i) => [
  (i >> 24) & 0xff,
  (i >> 16) & 0xff,
  (i >> 8) & 0xff,
  i & 0xff,
];

/// The private key at [path], such as "m/44'/7979'/0'/0/0".
BigInt _derive(Uint8List seed, String path) {
  var i = _hmac512(utf8.encode('Bitcoin seed'), seed);
  var k = _int(i.sublist(0, 32));
  var c = i.sublist(32);
  for (final part in path.split('/').skip(1)) {
    final hard = part.endsWith("'");
    final index =
        int.parse(hard ? part.substring(0, part.length - 1) : part) +
        (hard ? _hardened : 0);
    final data = hard
        ? [0, ..._bytes32(k), ..._ser32(index)]
        : [...(_curve.G * k)!.getEncoded(true), ..._ser32(index)];
    i = _hmac512(c, data);
    k = (_int(i.sublist(0, 32)) + k) % _curve.n;
    c = i.sublist(32);
  }
  return k;
}

String _legacyAddress(BigInt k) =>
    AuMessageSigner.p2pkhAddress((_curve.G * k)!.getEncoded(true));

void testAuPath() {
  group('AU hold address path', () {
    const mnemonic =
        'abandon abandon abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon about';
    final seed = _seed(mnemonic);

    test('the derivation here matches the BIP44 test vector', () {
      // Known first Bitcoin BIP44 address for this test phrase.
      expect(
        _legacyAddress(_derive(seed, "m/44'/0'/0'/0/0")),
        '1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA',
      );
    });

    test('AU uses its own coin type, never Bitcoin\'s', () {
      final path = autradeHoldOnlyCoins.single['derivation_path'] as String;
      expect(path, "m/44'/7979'");
      final coinType = path.split('/')[2];
      expect(coinType, isNot("0'"));
      expect(coinType, isNot("1'"));
    });

    test('the AU key is none of the same phrase\'s Bitcoin keys', () {
      final base = autradeHoldOnlyCoins.single['derivation_path'] as String;
      final au = _derive(seed, '$base/0\'/0/0');
      final auPub = (_curve.G * au)!.getEncoded(true);
      final auAddress = _legacyAddress(au);
      for (final purpose in ['44', '49', '84', '86']) {
        for (final account in [0, 1]) {
          for (final change in [0, 1]) {
            for (var index = 0; index < 5; index++) {
              final path = "m/$purpose'/0'/$account'/$change/$index";
              final btc = _derive(seed, path);
              expect(btc, isNot(au), reason: path);
              final btcPub = (_curve.G * btc)!.getEncoded(true);
              // Same x coordinate would mean the same taproot key.
              expect(btcPub.sublist(1), isNot(auPub.sublist(1)), reason: path);
              expect(_legacyAddress(btc), isNot(auAddress), reason: path);
            }
          }
        }
      }
      // The old path would have been the first Bitcoin BIP44 key.
      expect(
        _legacyAddress(_derive(seed, "m/44'/0'/0'/0/0")),
        isNot(auAddress),
      );
    });

    test('the discount text names both ways to hold the AU', () {
      for (final l in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(File('assets/translations/$l.json').readAsStringSync())
                as Map<String, dynamic>;
        final club = map['auiAuClubText'] as String;
        expect('{}'.allMatches(club).length, 1, reason: l);
        for (final key in [
          'auiAuClubText',
          'auiAuIntro',
          'auiAuOptionalNote',
        ]) {
          expect(map[key] as String, contains('AuTrade'), reason: '$l $key');
        }
      }
      final en =
          jsonDecode(File('assets/translations/en.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in ['auiAuClubText', 'auiAuIntro', 'auiAuOptionalNote']) {
        expect(en[key] as String, contains("wallet's own AU address"));
      }
      expect(
        File('web/fees/index.html').readAsStringSync(),
        contains("your AuTrade wallet's own AU address"),
      );
    });

    test('docs and import instructions name the new path', () {
      for (final path in [
        for (final l in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he'])
          'assets/translations/$l.json',
        'web/llms.txt',
        'web/agents/index.html',
      ]) {
        final text = File(path).readAsStringSync();
        expect(text, contains("m/44'/7979'/0'/0/0"), reason: path);
        expect(text, isNot(contains("m/44'/0'/0'/0/0")), reason: path);
      }
    });
  });
}
