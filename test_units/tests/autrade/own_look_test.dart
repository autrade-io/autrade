// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';

double _luminance(Color c) => c.computeLuminance();

double _contrastOnWhite(Color c) => (1.05) / (_luminance(c) + 0.05);

String _read(String path) => File(path).readAsStringSync();

void testOwnLook() {
  group('AuTrade own look', () {
    test('gold palette matches aurumcoin.com', () {
      expect(autradeGold, const Color(0xFFC9A227));
      expect(autradeGoldDeep, const Color(0xFF9C8B27));
    });

    test('small link gold is readable on white (WCAG AA)', () {
      expect(_contrastOnWhite(autradeGoldText), greaterThanOrEqualTo(4.5));
      expect(_contrastOnWhite(autradeGoldDeep), lessThan(4.5));
    });

    test('static pages use the dark gold for links and a title bar', () {
      for (final page in ['agents', 'fees', 'terms', 'help']) {
        final html = _read('web/$page/index.html');
        expect(html, contains('a{color:#7A6C1E}'), reason: page);
        expect(html, contains('h1::before'), reason: page);
        expect(html.toLowerCase(), isNot(contains('title-line.png')));
      }
    });

    test('key resources use only links shown on aurumcoin.com', () {
      final parts = _read('lib/views/autrade_info/info_page_parts.dart');
      final llms = _read('web/llms.txt');
      for (final link in [
        'https://github.com/aurumcoin-au/Aurumcoin-AU',
        'https://explorer.autrade.io',
        'https://www.aurumcoin.com/resources/',
        'https://www.aurumcoin.com/',
      ]) {
        expect(parts, contains(link));
        expect(llms, contains(link));
      }
      expect(llms, contains('## Key resources'));
      expect(
        _read('lib/views/autrade_info/agents_info_page.dart'),
        contains('AuKeyResourcesRow()'),
      );
    });

    test('info cards open with a title bar', () {
      final parts = _read('lib/views/autrade_info/info_page_parts.dart');
      expect(parts, contains('class AuTitleBar'));
      expect(parts, contains('AuTitleBar(title: title)'));
    });

    test('how it works names the open-source base', () {
      final en =
          jsonDecode(_read('assets/translations/en.json'))
              as Map<String, dynamic>;
      // Open source and GPL, with no third-party project named.
      expect(en['auiHelpOpenSource'], contains('open-source atomic swap'));
      expect(en['auiHelpOpenSource'], contains('GPL'));
      for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final t =
            jsonDecode(_read('assets/translations/$lang.json'))
                as Map<String, dynamic>;
        expect(t['auiHelpOpenSource'], isNot(contains('Komodo')), reason: lang);
      }
      expect(_read('web/help/index.html'), isNot(contains('Komodo')));
      // No third-party project named in texts users and agents read. The
      // KMD rewards box only shows for KMD, which AuTrade does not offer.
      for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final t =
            jsonDecode(_read('assets/translations/$lang.json'))
                as Map<String, dynamic>;
        final named = t.entries
            .where(
              (e) =>
                  e.value is String && (e.value as String).contains('Komodo'),
            )
            .map((e) => e.key)
            .toList();
        expect(named, ['rewardBoxTitle'], reason: lang);
      }
      for (final page in [
        'web/llms.txt',
        'web/fees/fees.json',
        'web/fees/index.html',
        'web/agents/index.html',
        'web/terms/index.html',
      ]) {
        expect(_read(page), isNot(contains('Komodo')), reason: page);
      }
      expect(
        _read('lib/views/autrade_info/help_info_page.dart'),
        contains('auiHelpOpenSource'),
      );
    });

    test('wallet screen shows the AU fee discount card first', () {
      final main = _read(
        'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
      );
      final card = main.indexOf('AuWalletDiscountCard()');
      expect(card, greaterThan(0));
      expect(card, lessThan(main.indexOf('WalletOverview(')));
    });

    test('cards, tabs and buttons have their own shape', () {
      for (final theme in [
        'app_theme/lib/src/light/theme_global_light.dart',
        'app_theme/lib/src/dark/theme_global_dark.dart',
      ]) {
        final src = _read(theme);
        expect(src, contains('UnderlineTabIndicator'), reason: theme);
        expect(src, contains('Radius.circular(16)'), reason: theme);
      }
      // The side menu shows the open item by its background only, with no
      // bar beside it (Dec 24).
      expect(
        _read(
          'lib/views/common/main_menu/main_menu_desktop_item.dart',
        ).contains('menu-active-bar-'),
        isFalse,
      );
    });
  });
}
