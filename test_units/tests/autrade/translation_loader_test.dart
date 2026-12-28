// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/shared/utils/translation_loader.dart';

/// An asset bundle that serves only the files it was given and counts reads.
class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);

  final Map<String, String> files;
  int reads = 0;

  @override
  Future<ByteData> load(String key) async {
    reads++;
    final text = files[key];
    if (text == null) throw FlutterError('Unable to load asset: "$key".');
    return ByteData.sublistView(Uint8List.fromList(text.codeUnits));
  }
}

void testTranslationLoader() {
  group('SafeTranslationLoader', () {
    test('reads a language file', () async {
      final bundle = _FakeBundle({'t/he.json': '{"a":"b"}'});
      final loader = SafeTranslationLoader(bundle: bundle);
      expect(await loader.load('t', const Locale('he')), {'a': 'b'});
    });

    test('falls back to English when a language cannot be read', () async {
      final bundle = _FakeBundle({'t/en.json': '{"a":"English"}'});
      final loader = SafeTranslationLoader(bundle: bundle);
      expect(await loader.load('t', const Locale('he')), {'a': 'English'});
    });

    test('never throws, even with no files at all', () async {
      final loader = SafeTranslationLoader(bundle: _FakeBundle({}));
      expect(await loader.load('t', const Locale('he')), isEmpty);
    });

    test('retries once and does not keep a failed read', () async {
      final bundle = _FakeBundle({});
      expect(
        await SafeTranslationLoader.tryRead('t', 'he', bundle: bundle),
        isNull,
      );
      expect(bundle.reads, 2);
      bundle.files['t/he.json'] = '{"a":"b"}';
      expect(await SafeTranslationLoader.tryRead('t', 'he', bundle: bundle), {
        'a': 'b',
      });
    });
  });
}
