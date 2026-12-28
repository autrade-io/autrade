// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/shared/utils/ltr_amount.dart';
import 'package:web_dex/views/coming_soon/coming_soon_page.dart';

/// Removes text already inside left-to-right isolates (U+2066 .. U+2069).
String _outsideIsolates(String text) =>
    text.replaceAll(RegExp('\u2066[^\u2069]*\u2069'), '');

void testRtlIsolates() {
  for (final locale in ['he', 'ar']) {
    test('$locale: Latin pairs and prefixed Latin words are isolated', () {
      final map =
          jsonDecode(
                File('assets/translations/$locale.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final pair = RegExp(r'(?<![:/\w])[A-Za-z0-9]+/[A-Za-z0-9]');
      // A Hebrew prefix with a hyphen or maqaf, or an Arabic letter written
      // straight onto a Latin word.
      final prefixed = RegExp(
        '[\u05d0-\u05ea][\u05be-][A-Za-z0-9]|[\u0600-\u06ff][A-Za-z0-9]',
      );
      final bad = <String>[];
      map.forEach((key, value) {
        if (value is! String) return;
        final rest = _outsideIsolates(value);
        if (pair.hasMatch(rest) || prefixed.hasMatch(rest)) bad.add(key);
        // Every isolate is closed.
        expect(
          '\u2066'.allMatches(value).length,
          '\u2069'.allMatches(value).length,
          reason: key,
        );
      });
      expect(bad, isEmpty);
    });

    test('$locale: an amount and its unit stay together, left to right', () {
      final map =
          jsonDecode(
                File('assets/translations/$locale.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      // "0.001 AU", "{} BTC", "1 mAU": the number and the unit must sit in
      // one left-to-right isolate, or the line shows "BTC 0.001".
      final amount = RegExp(
        r'(\{\}|\d[\d.,]*)\s\u2066?(m?AU|BTC|ETH|USDC|sats?|gwei|USD)(?![A-Za-z])',
      );
      final bad = <String>[];
      map.forEach((key, value) {
        if (value is! String) return;
        for (final m in amount.allMatches(value)) {
          final before = m.start > 0 ? value[m.start - 1] : '';
          if (before != '\u2066') bad.add('$key: ${m[0]}');
        }
      });
      expect(bad, isEmpty);
    });
  }

  test('sale and AU screens build amounts with ltrAmount', () {
    expect(ltrAmount('0.00100000', 'BTC'), '\u20660.00100000 BTC\u2069');
    for (final path in [
      'lib/views/autrade_info/au_hold_card.dart',
      'lib/views/wallet/wallet_page/common/au_coin_row.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(RegExp(r"\} (AU|BTC)'").hasMatch(src), isFalse, reason: path);
    }
  });
}

void testComingSoonScroll() {
  test('the Buy/Sell explanation names no provider and no date', () {
    for (final locale in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final map =
          jsonDecode(
                File('assets/translations/$locale.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      for (final key in [
        'auiFiatWhat',
        'auiFiatHow',
        'auiFiatNotYet',
        'auiFiatToday',
        'auiFiatGoSwap',
      ]) {
        final text = map[key] as String?;
        expect(text, isNotNull, reason: '$locale $key');
        expect(
          RegExp(
            r'banxa|ramp|moonpay|transak|20[0-9][0-9]',
            caseSensitive: false,
          ).hasMatch(text!),
          isFalse,
          reason: '$locale $key',
        );
      }
    }
  });

  test('both themes always show the scrollbar', () {
    for (final path in [
      'app_theme/lib/src/light/theme_global_light.dart',
      'app_theme/lib/src/dark/theme_global_dark.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('thumbVisibility: WidgetStateProperty.all<bool>(true)'),
        reason: path,
      );
    }
  });

  // The content area under the top bar and banner, at common screen sizes.
  for (final size in const [Size(1086, 580), Size(1640, 890), Size(390, 640)]) {
    testWidgets('coming-soon page reaches its last button at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ComingSoonPage(title: 'Buy / Sell', explainFiat: true),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('fiat-explanation')), findsOneWidget);
      expect(find.byKey(const Key('fiat-go-swap')), findsOneWidget);
      final button = find.byKey(const Key('coming-soon-website'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      final rect = tester.getRect(button);
      expect(rect.bottom, lessThanOrEqualTo(size.height));
      expect(rect.top, greaterThanOrEqualTo(0));
    });
  }
}
