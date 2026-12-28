// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_ui/komodo_ui.dart' show TrendPercentageText;

String _read(String path) => File(path).readAsStringSync();

/// All Dart files under [dir], tests left out.
Iterable<File> _dartFiles(String dir) => Directory(dir)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.contains('/test/'));

void testTrendColors() {
  group('price up and down colors', () {
    test('one pair, the CoinMarketCap green and red', () {
      expect(PriceTrendColors.up, const Color(0xFF16C784));
      expect(PriceTrendColors.down, const Color(0xFFEA3943));
    });

    test('light and dark mode use the same pair everywhere', () {
      final light = ThemeCustomLight();
      final dark = ThemeCustomDark();
      for (final c in [light, dark]) {
        expect(c.increaseColor, PriceTrendColors.up);
        expect(c.decreaseColor, PriceTrendColors.down);
        expect(c.bidsColor, PriceTrendColors.up);
        expect(c.asksColor, PriceTrendColors.down);
      }
    });

    test('warnings keep their own color', () {
      const warning = Color.fromRGBO(229, 33, 103, 1);
      expect(ThemeCustomLight().warningColor, warning);
      expect(ThemeCustomDark().warningColor, warning);
      expect(ThemeCustomLight().warningColor, isNot(PriceTrendColors.down));
    });

    test('the themes take the pair from the one place', () {
      for (final path in [
        'app_theme/lib/src/light/theme_custom_light.dart',
        'app_theme/lib/src/dark/theme_custom_dark.dart',
      ]) {
        final src = _read(path);
        for (final name in [
          'increaseColor',
          'decreaseColor',
          'bidsColor',
          'asksColor',
        ]) {
          expect(
            RegExp(
              'final Color $name = PriceTrendColors\\.(up|down);',
            ).hasMatch(src),
            isTrue,
            reason: '$path $name',
          );
        }
        for (final old in ['00C3AA', '00C058']) {
          expect(src.toUpperCase().contains(old), isFalse, reason: path);
        }
      }
    });

    test('charts use the theme pair, not Flutter green and red', () {
      for (final path in [
        'lib/views/wallet/coin_details/coin_details_info/charts/coin_sparkline.dart',
        'lib/views/wallet/coin_details/coin_details_info/charts/portfolio_profit_loss_chart.dart',
      ]) {
        final src = _read(path);
        expect(src.contains('Colors.green'), isFalse, reason: path);
        expect(src.contains('Colors.red'), isFalse, reason: path);
        expect(
          src.contains('theme.custom.increaseColor'),
          isTrue,
          reason: path,
        );
        expect(
          src.contains('theme.custom.decreaseColor'),
          isTrue,
          reason: path,
        );
      }
    });

    test('error notices use the warning color, not the price red', () {
      for (final path in [
        'lib/views/wallet/coin_details/faucet/faucet_view.dart',
        'lib/views/settings/widgets/security_settings/security_action_plate.dart',
      ]) {
        final src = _read(path);
        expect(src.contains('decreaseColor'), isFalse, reason: path);
        expect(src.contains('theme.custom.warningColor'), isTrue, reason: path);
      }
    });

    test('every change percentage in the app passes both colors', () {
      var count = 0;
      for (final f in [
        ..._dartFiles('lib'),
        ..._dartFiles('packages/komodo_ui_kit/lib'),
      ]) {
        final src = f.readAsStringSync();
        var at = src.indexOf('TrendPercentageText(');
        while (at >= 0) {
          count++;
          final end = src.indexOf(';', at);
          final call = src.substring(at, end < 0 ? src.length : end);
          expect(call.contains('upColor:'), isTrue, reason: f.path);
          expect(call.contains('downColor:'), isTrue, reason: f.path);
          at = src.indexOf('TrendPercentageText(', at + 1);
        }
      }
      expect(count, greaterThanOrEqualTo(8));
    });

    for (final mode in ['light', 'dark']) {
      testWidgets('a rise shows green and a fall red in $mode mode', (
        tester,
      ) async {
        final custom = mode == 'light' ? ThemeCustomLight() : ThemeCustomDark();
        Widget box(double p) => TrendPercentageText(
          percentage: p,
          upColor: custom.increaseColor,
          downColor: custom.decreaseColor,
          enableAnimation: false,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: mode == 'light' ? ThemeData.light() : ThemeData.dark(),
            home: Scaffold(body: Column(children: [box(3.2), box(-1.5)])),
          ),
        );
        final texts = tester.widgetList<Text>(find.byType(Text)).toList();
        final up = texts.firstWhere((t) => t.data?.contains('3.2') ?? false);
        final down = texts.firstWhere((t) => t.data?.contains('1.5') ?? false);
        Color? colorOf(Text t) =>
            t.style?.color ??
            DefaultTextStyle.of(tester.element(find.byWidget(t))).style.color;
        expect(colorOf(up), PriceTrendColors.up);
        expect(colorOf(down), PriceTrendColors.down);
      });
    }
  });
}
