import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:web_dex/shared/utils/utils.dart';

/// Loads the translation files without ever taking the app down.
///
/// The default loader reads a language file once and keeps a failed read in
/// the asset cache, so one dropped request while switching language left the
/// whole app on an error screen until the page was reloaded. This loader
/// reads the file without the cache, tries twice, and when a language still
/// cannot be read it falls back to English instead of failing.
class SafeTranslationLoader extends AssetLoader {
  const SafeTranslationLoader({this.fallbackLanguageCode = 'en', this.bundle});

  final String fallbackLanguageCode;

  /// The bundle to read from; the app's own assets when null.
  final AssetBundle? bundle;

  static String filePath(String basePath, String languageCode) =>
      '$basePath/$languageCode.json';

  /// Reads one language file, trying twice. Returns null if it cannot be read
  /// or is not a translation file.
  static Future<Map<String, dynamic>?> tryRead(
    String basePath,
    String languageCode, {
    AssetBundle? bundle,
  }) async {
    final assets = bundle ?? rootBundle;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final text = await assets.loadString(
          filePath(basePath, languageCode),
          cache: false,
        );
        final decoded = json.decode(text);
        if (decoded is Map<String, dynamic>) return decoded;
        return null;
      } catch (e) {
        log(
          'Could not read the $languageCode translation file '
          '(attempt ${attempt + 1}): $e',
          path: 'SafeTranslationLoader',
          isError: true,
        );
      }
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final translations = await tryRead(
      path,
      locale.languageCode,
      bundle: bundle,
    );
    if (translations != null) return translations;
    if (locale.languageCode != fallbackLanguageCode) {
      final fallback = await tryRead(
        path,
        fallbackLanguageCode,
        bundle: bundle,
      );
      if (fallback != null) return fallback;
    }
    // Nothing could be read: show the keys rather than an error screen.
    return <String, dynamic>{};
  }
}
