// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void testBrowserNotes() {
  group('browser storage warnings', () {
    test('both notes exist in every language', () {
      for (final l in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(_read('assets/translations/$l.json'))
                as Map<String, dynamic>;
        for (final key in ['auiSeedBrowserNote', 'auiSwapKeepOpenNote']) {
          final text = map[key] as String?;
          expect(text, isNotNull, reason: '$l $key');
          expect(text!.trim(), isNotEmpty, reason: '$l $key');
        }
      }
      final en =
          jsonDecode(_read('assets/translations/en.json'))
              as Map<String, dynamic>;
      expect(en['auiSeedBrowserNote'], contains('site data'));
      expect(en['auiSeedBrowserNote'], contains('seed phrase'));
      expect(en['auiSwapKeepOpenNote'], contains('Keep this page open'));
      expect(en['auiSwapKeepOpenNote'], contains('refund'));
    });

    test('the backup note is on the seed screen and in Security', () {
      expect(
        _read(
          'lib/views/settings/widgets/security_settings/seed_settings/seed_show.dart',
        ),
        contains('auiSeedBrowserNote'),
      );
      expect(
        _read(
          'lib/views/settings/widgets/security_settings/security_settings_main_page.dart',
        ),
        contains('auiSeedBrowserNote'),
      );
    });

    test('the swap note shows only while a swap is unfinished', () {
      final src = _read('lib/views/dex/entity_details/swap/swap_details.dart');
      expect(src, contains('if (!swapStatus.isCompleted && !isFailed)'));
      expect(src, contains('auiSwapKeepOpenNote'));
    });
  });
}
