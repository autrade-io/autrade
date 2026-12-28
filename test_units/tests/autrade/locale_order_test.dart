// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/views/main_layout/widgets/language_picker.dart';

void testLocaleOrder() {
  test('English is first and Hebrew is last in the language list', () {
    expect(localeList.first.languageCode, 'en');
    expect(localeList.last.languageCode, 'he');
  });

  test('every listed language has a file, a native name and all keys', () {
    final english =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final locale in localeList) {
      final code = locale.languageCode;
      final file = File('assets/translations/$code.json');
      expect(file.existsSync(), isTrue, reason: code);
      expect(kLanguageNativeNames.containsKey(code), isTrue, reason: code);
      final strings =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final missing = english.keys.where((k) => !strings.containsKey(k));
      expect(missing, isEmpty, reason: '$code is missing keys');
    }
  });

  test('every translation keeps the English placeholders', () {
    final placeholder = RegExp(r'\{[^}]*\}');
    List<String> placeholders(Object? value) =>
        placeholder.allMatches('$value').map((m) => m[0]!).toList()..sort();

    final english =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final locale in localeList) {
      final code = locale.languageCode;
      final strings =
          jsonDecode(File('assets/translations/$code.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final entry in english.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          final translated = strings[entry.key] as Map<String, dynamic>;
          for (final form in value.entries) {
            expect(
              placeholders(translated[form.key]),
              placeholders(form.value),
              reason: '$code ${entry.key}.${form.key}',
            );
          }
        } else {
          expect(
            placeholders(strings[entry.key]),
            placeholders(value),
            reason: '$code ${entry.key}',
          );
        }
      }
    }
  });

  test('Arabic and Hebrew are offered as right-to-left languages', () {
    final codes = localeList.map((l) => l.languageCode).toList();
    expect(codes, containsAll(<String>['ar', 'he']));
    expect(codes.indexOf('ar'), lessThan(codes.indexOf('he')));
  });
}
