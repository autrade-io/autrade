// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Settings > General > Download logs (Dec 28 check on the test site): the
/// file carries our name and its real type, and the screen says whether it
/// was saved.
void testDownloadLogs() {
  test('the log file is named autrade_log_ and saved as .txt.gz', () {
    final logger = File(
      'lib/services/logger/universal_logger.dart',
    ).readAsStringSync();
    expect(logger.contains("'autrade_log_\$date'"), isTrue);
    expect(logger.contains('komodo_wallet_log'), isFalse);
    final web = File(
      'lib/services/file_loader/file_loader_web.dart',
    ).readAsStringSync();
    expect(web.contains("'\$fileNameWithExt.gz'"), isTrue);
    expect(web.contains("'\$fileNameWithExt.zip'"), isFalse);
    expect(web.contains("CompressionStream('gzip')"), isTrue);
  });

  test('a failed save reaches the screen instead of being hidden', () {
    final web = File(
      'lib/services/file_loader/file_loader_web.dart',
    ).readAsStringSync();
    final compressed = web.substring(web.indexOf('_saveAsCompressedFile({'));
    expect(
      compressed.substring(0, compressed.indexOf('Future<void> upload(')),
      contains('rethrow;'),
    );
    final logger = File(
      'lib/services/logger/universal_logger.dart',
    ).readAsStringSync();
    expect(
      logger.contains("throw StateError('Logger not initialized')"),
      isTrue,
    );
    final screen = File(
      'lib/views/settings/widgets/general_settings/settings_download_logs.dart',
    ).readAsStringSync();
    expect(screen.contains('LocaleKeys.auiLogsSaved'), isTrue);
    expect(screen.contains('LocaleKeys.auiLogsSaveFailed'), isTrue);
    expect(screen.contains("Key('settings-download-logs-result')"), isTrue);
  });

  test('the saved and failed lines are in all 8 languages', () {
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final m =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final k in ['auiLogsSaved', 'auiLogsSaveFailed']) {
        expect((m[k] as String?)?.trim(), isNotEmpty, reason: '$lang $k');
      }
    }
  });
}

/// Settings > General > Licenses opens in the site's look (Dec 28).
void testLicensesPage() {
  test(
    'the licenses screen has the logo, gold line, back button and copyright',
    () {
      final src = File(
        'lib/views/settings/widgets/general_settings/settings_licenses.dart',
      ).readAsStringSync();
      // Opened as its own page, so it gets a back button.
      expect(src.contains('MaterialPageRoute<void>('), isTrue);
      expect(src.contains('const AutradeLicensesPage()'), isTrue);
      expect(src.contains('showLicensePage('), isFalse);
      expect(src.contains('AuTradeLogo(height: 48)'), isTrue);
      expect(src.contains('BorderSide(color: autradeGold, width: 2)'), isTrue);
      // The title and back arrow use the page's text colour, not the light
      // onSurface.
      expect(src.contains('foregroundColor: ink'), isTrue);
      expect(src.contains('iconTheme: IconThemeData(color: ink)'), isTrue);
      expect(src.contains('foregroundColor: scheme.onSurface'), isFalse);
      // The copyright line stays left to right on Hebrew and Arabic screens.
      expect(
        src.contains(r"'\u2066\u00A9 2027 AuTrade.io \u00B7 GPL-3.0\u2069'"),
        isTrue,
      );
      // Our own notices are still added to the list.
      expect(src.contains('registerAutradeLicenses();'), isTrue);
      for (final f in [
        'assets/legal/AUTRADE-NOTICE.txt',
        'assets/legal/GPL-3.0.txt',
        'assets/legal/COPYRIGHT.txt',
      ]) {
        expect(File(f).existsSync(), isTrue, reason: f);
      }
    },
  );
}

void testHelpPageNoFullLink() {
  test('in-app help has no full-page link; fees and agents keep it', () {
    final help = File(
      'lib/views/autrade_info/help_info_page.dart',
    ).readAsStringSync();
    expect(help.contains('InfoFullPageLink'), isFalse);
    expect(
      File(
        'lib/views/autrade_info/fees_info_page.dart',
      ).readAsStringSync().contains("InfoFullPageLink(path: '/fees/')"),
      isTrue,
    );
    expect(
      File(
        'lib/views/autrade_info/agents_info_page.dart',
      ).readAsStringSync().contains("InfoFullPageLink(path: '/agents/')"),
      isTrue,
    );
  });

  test('the real-funds note no longer asks to check the fee in the quote', () {
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      final note = texts['auiPreviewNote'] as String;
      expect(note.contains('AuTrade'), isTrue, reason: lang);
      expect(RegExp(r'[.。]').allMatches(note).length, 1, reason: lang);
    }
    for (final page in ['web/help/index.html', 'web/fees/index.html']) {
      expect(
        File(page).readAsStringSync().contains('Check the fee in the quote'),
        isFalse,
        reason: page,
      );
    }
  });
}
