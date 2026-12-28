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
