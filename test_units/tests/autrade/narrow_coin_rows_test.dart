// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/views/wallet/wallet_page/common/au_coin_row.dart';
import 'package:web_dex/views/wallet/wallet_page/common/grouped_asset_ticker_item.dart';

const _offerEn = '0.001 AU for 0.001 BTC, once per user';

/// The Hebrew offer, read from the app's own translation.
final String _offerHe =
    (jsonDecode(File('assets/translations/he.json').readAsStringSync())
            as Map<String, dynamic>)['auiCoinOffer']
        as String;

/// Loads the app's own fonts, so widths are measured as on a phone.
Future<void> _loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('Montserrat', [
    'Montserrat-400.ttf',
    'Montserrat-500.ttf',
    'Montserrat-600.ttf',
  ]);
  await load('Heebo', ['Heebo-400.ttf', 'Heebo-500.ttf']);
}

const _font = TextStyle(
  fontFamily: 'Montserrat',
  fontFamilyFallback: ['Heebo'],
);

/// The app's offer style (bodyMedium): 16 pixels, light.
const _offerStyle = TextStyle(
  fontFamily: 'Montserrat',
  fontFamilyFallback: ['Heebo'],
  fontSize: 16,
  fontWeight: FontWeight.w300,
);

double _width(String text, TextStyle style) {
  final p = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}

Future<double?> _offerFontSize(
  WidgetTester tester,
  String text,
  double width,
  TextDirection direction,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: direction,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: AuOfferText(text, style: _offerStyle),
          ),
        ),
      ),
    ),
  );
  final shown = tester.widget<Text>(find.byKey(const Key('au-coin-offer')));
  return shown.style?.fontSize;
}

void testNarrowCoinRows() {
  group('Coin rows on narrow screens:', () {
    test('desktop keeps the chart and the end slot at any width', () {
      for (final w in [200.0, 600.0, 1200.0]) {
        expect(tickerRowParts(w, mobile: false, expandButton: false), (
          chart: true,
          gap: true,
        ));
      }
    });

    test('a folded phone drops the chart and the empty end slot', () {
      expect(tickerRowParts(280, mobile: true, expandButton: false), (
        chart: false,
        gap: false,
      ));
    });

    test('a phone too narrow for the chart drops it', () {
      expect(tickerRowParts(329, mobile: true, expandButton: false), (
        chart: false,
        gap: false,
      ));
    });

    test('a wider phone keeps the chart and drops only the empty slot', () {
      expect(tickerRowParts(360, mobile: true, expandButton: false), (
        chart: true,
        gap: false,
      ));
    });

    test('a wide phone keeps everything', () {
      expect(tickerRowParts(420, mobile: true, expandButton: false), (
        chart: true,
        gap: true,
      ));
    });

    test('the expand button always keeps its slot', () {
      for (final w in [260.0, 329.0, 420.0]) {
        expect(tickerRowParts(w, mobile: true, expandButton: true).gap, isTrue);
      }
      expect(
        tickerRowParts(360, mobile: true, expandButton: true).chart,
        isFalse,
      );
    });

    testWidgets('in the app font, names stay on one line and prices fit', (
      tester,
    ) async {
      await _loadAppFonts();
      final name = _font.copyWith(fontSize: 14, fontWeight: FontWeight.w500);
      final value = _font.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
      final change = _font.copyWith(fontSize: 16);
      final longestName = [
        'Ethereum',
        'USD Coin',
        'Bitcoin',
      ].map((n) => _width(n, name)).reduce((a, b) => a > b ? a : b);
      // Icon, gaps, price and change, as TrendPercentageText draws them.
      final ethPrice =
          16 + 4 + _width(r'$2,951.23', value) + _width(' (+1.12%)', change);
      for (var w = 271.0; w <= 700; w += 1) {
        // A coin with related assets keeps its expand button, so its
        // name has room from a slightly wider row.
        for (final button in [false, if (w >= 330) true]) {
          final p = tickerRowParts(w, mobile: true, expandButton: button);
          final shares = 3 + 4 + (p.chart ? 2 : 0);
          final room = w - (p.gap ? 48 : 0);
          final nameRoom = room * 3 / shares - 42;
          final priceRoom = room * 4 / shares;
          expect(nameRoom, greaterThanOrEqualTo(longestName), reason: '$w');
          // Scaled down by at most 5%.
          expect(priceRoom / ethPrice, greaterThan(0.95), reason: '$w');
        }
      }
    });

    testWidgets('AU offer keeps its size where it fits on one line', (
      tester,
    ) async {
      await _loadAppFonts();
      expect(
        await _offerFontSize(tester, _offerEn, 400, TextDirection.ltr),
        16,
      );
      expect(
        await _offerFontSize(tester, _offerHe, 400, TextDirection.rtl),
        16,
      );
    });

    testWidgets('AU offer gets smaller on a narrow row, LTR and RTL', (
      tester,
    ) async {
      await _loadAppFonts();
      // A normal phone: one step smaller in Hebrew, English still fits.
      expect(
        await _offerFontSize(tester, _offerEn, 329, TextDirection.ltr),
        16,
      );
      expect(
        await _offerFontSize(tester, _offerHe, 329, TextDirection.rtl),
        14,
      );
      // A folded phone: the "AU" line's size in Hebrew.
      expect(
        await _offerFontSize(tester, _offerEn, 280, TextDirection.ltr),
        14,
      );
      expect(
        await _offerFontSize(tester, _offerHe, 280, TextDirection.rtl),
        12,
      );
      expect(tester.takeException(), isNull);
    });

    test('AU offer style returns the base when no smaller size is left', () {
      const base = TextStyle(fontSize: 12);
      expect(
        auOfferStyle(_offerEn, base, 10, textDirection: TextDirection.ltr),
        same(base),
      );
    });
  });
}
