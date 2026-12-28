// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/model/orderbook/order.dart';
import 'package:web_dex/model/orderbook/orderbook.dart';
import 'package:web_dex/views/dex/market_strip/market_strip.dart';
import 'package:web_dex/views/dex/market_strip/market_strip_data.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_table.dart';

String _read(String path) => File(path).readAsStringSync();

class _NoCoinsRepo implements CoinsRepo {
  @override
  Coin? getCoin(String abbr) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Rational _r(String s) => Rational.parse(s);

Order _o(OrderDirection d, String price, String vol, String id) => Order(
  base: 'BTC',
  rel: 'ETH',
  direction: d,
  price: _r(price),
  maxVolume: _r(vol),
  uuid: id,
);

/// A filled order book for BTC/ETH (sample numbers).
Orderbook marketStripFixtureBook() {
  final asks = [
    _o(OrderDirection.ask, '27.10', '1.0', 'a3'),
    _o(OrderDirection.ask, '26.50', '0.2', 'a1'),
    _o(OrderDirection.ask, '26.80', '0.5', 'a2'),
  ];
  final bids = [
    _o(OrderDirection.bid, '26.00', '0.6', 'b2'),
    _o(OrderDirection.bid, '26.30', '0.3', 'b1'),
    _o(OrderDirection.bid, '25.70', '1.2', 'b3'),
  ];
  Rational sum(List<Order> l) =>
      l.fold(Rational.zero, (s, o) => s + o.maxVolume);
  return Orderbook(
    base: 'BTC',
    rel: 'ETH',
    bidsBaseVolTotal: sum(bids),
    bidsRelVolTotal: Rational.zero,
    asksBaseVolTotal: sum(asks),
    asksRelVolTotal: Rational.zero,
    bids: bids,
    asks: asks,
    timestamp: 0,
  );
}

const _langs = ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he'];
const _keys = [
  'auiMarketPrice',
  'auiMarketChange24h',
  'auiMarketBestBuy',
  'auiMarketBestSell',
  'auiOrderBookAmount',
  'auiOrderBookTotal',
  'auiOrderBookSpread',
];

void testMarketStrip() {
  group('market strip and order book totals', () {
    test('market price is base over rel in dollars', () {
      expect(pairPrice(94250, 3506.25), closeTo(26.8806, 0.0001));
      expect(pairPrice(null, 3506.25), isNull);
      expect(pairPrice(94250, null), isNull);
      expect(pairPrice(94250, 0), isNull);
      expect(pairPrice(0, 3506.25), isNull);
    });

    test('24h change of the pair from both coins', () {
      // +2.41% against -1.87%: the pair rose about 4.36%.
      expect(pairChangePercent(2.41, -1.87), closeTo(4.3615, 0.001));
      expect(pairChangePercent(0, 0), 0);
      expect(pairChangePercent(-5, -5), closeTo(0, 1e-9));
      expect(pairChangePercent(null, 1), isNull);
      expect(pairChangePercent(1, null), isNull);
      expect(pairChangePercent(1, -100), isNull);
    });

    test('best buy is the highest bid, best sell the lowest ask', () {
      final book = marketStripFixtureBook();
      expect(bestBid(book.bids), _r('26.30'));
      expect(bestAsk(book.asks), _r('26.50'));
      expect(bestBid(const []), isNull);
      expect(bestAsk(const []), isNull);
    });

    test('spread is the gap in percent of the middle price', () {
      expect(spreadPercent(_r('26.50'), _r('26.30')), closeTo(0.7576, 0.0001));
      expect(spreadPercent(_r('10'), _r('10')), 0);
      expect(spreadPercent(null, _r('1')), isNull);
      expect(spreadPercent(_r('1'), null), isNull);
      expect(spreadPercent(_r('0'), _r('1')), isNull);
    });

    test('running totals add up from the best price outward', () {
      final asks = [
        _o(OrderDirection.ask, '26.50', '0.2', 'a1'),
        _o(OrderDirection.ask, '26.80', '0.5', 'a2'),
        _o(OrderDirection.ask, '27.10', '1.0', 'a3'),
      ];
      expect(cumulativeVolumes(asks), [_r('0.2'), _r('0.7'), _r('1.7')]);
      expect(cumulativeVolumes(const []), isEmpty);
    });

    test('strip values: empty, without a book, and with a book', () {
      expect(MarketStripData.empty.marketPrice, isNull);
      expect(MarketStripData.empty.bestBuy, isNull);
      final noBook = MarketStripData.compute(
        baseUsd: 94250,
        relUsd: 3506.25,
        baseChange24h: 2.41,
        relChange24h: -1.87,
      );
      expect(noBook.marketPrice, isNotNull);
      expect(noBook.change24h, isNotNull);
      expect(noBook.bestBuy, isNull);
      expect(noBook.bestSell, isNull);
      final full = MarketStripData.compute(
        baseUsd: 94250,
        relUsd: 3506.25,
        baseChange24h: 2.41,
        relChange24h: -1.87,
        orderbook: marketStripFixtureBook(),
      );
      expect(full.bestBuy, _r('26.30'));
      expect(full.bestSell, _r('26.50'));
    });

    test('labels are in all 8 languages', () {
      for (final l in _langs) {
        final m =
            jsonDecode(_read('assets/translations/$l.json'))
                as Map<String, dynamic>;
        for (final k in _keys) {
          expect((m[k] as String?)?.trim(), isNotEmpty, reason: '$l $k');
        }
      }
      final he =
          jsonDecode(_read('assets/translations/he.json'))
              as Map<String, dynamic>;
      for (final k in _keys) {
        expect(RegExp(r'[\u0590-\u05FF]').hasMatch(he[k] as String), isTrue);
      }
      expect(LocaleKeys.auiMarketPrice, 'auiMarketPrice');
      expect(LocaleKeys.auiOrderBookSpread, 'auiOrderBookSpread');
    });

    test('both swap forms show the strip; nothing else is removed', () {
      for (final p in [
        'lib/views/dex/simple/form/taker/taker_form_layout.dart',
        'lib/views/dex/simple/form/maker/maker_form_layout.dart',
      ]) {
        final s = _read(p);
        expect(
          s.contains('TakerMarketStrip()') || s.contains('MakerMarketStrip()'),
          isTrue,
          reason: p,
        );
        expect(s.contains('MarketStrip(),'), isTrue, reason: p);
      }
      final strip = _read('lib/views/dex/market_strip/market_strip.dart');
      expect(strip.contains('candle'), isFalse);
      expect(strip.toLowerCase().contains('volume24'), isFalse);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('strip shows -- when nothing is known (${mode.name})', (
        tester,
      ) async {
        theme.mode = mode;
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 900,
                child: MarketStripView(data: MarketStripData.empty),
              ),
            ),
          ),
        );
        expect(find.text(marketStripNoValue), findsNWidgets(4));
        theme.mode = ThemeMode.dark;
      });

      testWidgets('strip colors a rise green and a fall red (${mode.name})', (
        tester,
      ) async {
        theme.mode = mode;
        Future<Color?> changeColor(double change) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 900,
                  child: MarketStripView(
                    relAbbr: 'ETH',
                    data: MarketStripData(
                      marketPrice: 26.88,
                      change24h: change,
                      bestBuy: _r('26.30'),
                      bestSell: _r('26.50'),
                    ),
                  ),
                ),
              ),
            ),
          );
          final cell = find.byKey(const Key('market-strip-change'));
          final value = tester
              .widgetList<Text>(
                find.descendant(of: cell, matching: find.byType(Text)),
              )
              .last;
          return value.style?.color;
        }

        expect(await changeColor(4.36), PriceTrendColors.up);
        expect(find.text('+4.36%'), findsOneWidget);
        expect(find.textContaining('26.3'), findsOneWidget);
        expect(find.textContaining('26.5'), findsOneWidget);
        expect(await changeColor(-1.2), PriceTrendColors.down);
        expect(find.text('-1.20%'), findsOneWidget);
        expect(find.text(marketStripNoValue), findsNothing);
        theme.mode = ThemeMode.dark;
      });

      testWidgets('order book: totals, colors and spread (${mode.name})', (
        tester,
      ) async {
        theme.mode = mode;
        await tester.pumpWidget(
          RepositoryProvider<CoinsRepo>.value(
            value: _NoCoinsRepo(),
            child: MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 360,
                  height: 500,
                  child: OrderbookTable(marketStripFixtureBook()),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        String total(String id) =>
            tester.widget<Text>(find.byKey(Key('orderbook-total-$id'))).data!;
        expect(total('a1'), '0.20');
        expect(total('a2'), '0.70');
        expect(total('a3'), '1.70');
        expect(total('b1'), '0.30');
        expect(total('b2'), '0.90');
        expect(total('b3'), '2.10');
        final spread = tester.widget<Text>(
          find.byKey(const Key('orderbook-spread')),
        );
        expect(spread.data, endsWith('0.76%'));
        // Sells above the middle in red, buys below in green.
        final askY = tester
            .getCenter(find.byKey(const Key('orderbook-ask-item-a1')))
            .dy;
        final midY = tester
            .getCenter(find.byKey(const Key('orderbook-spread')))
            .dy;
        final bidY = tester
            .getCenter(find.byKey(const Key('orderbook-bid-item-b1')))
            .dy;
        expect(askY, lessThan(midY));
        expect(bidY, greaterThan(midY));
        final askPrice = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byKey(const Key('orderbook-ask-item-a1')),
                matching: find.byType(Text),
              ),
            )
            .map((t) => t.style?.color)
            .toSet();
        expect(askPrice, contains(PriceTrendColors.down));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        theme.mode = ThemeMode.dark;
      });

      testWidgets(
        'order book spread shows -- with one side empty (${mode.name})',
        (tester) async {
          theme.mode = mode;
          final full = marketStripFixtureBook();
          final oneSide = Orderbook(
            base: 'BTC',
            rel: 'ETH',
            bidsBaseVolTotal: Rational.zero,
            bidsRelVolTotal: Rational.zero,
            asksBaseVolTotal: full.asksBaseVolTotal,
            asksRelVolTotal: Rational.zero,
            bids: const [],
            asks: full.asks,
            timestamp: 0,
          );
          await tester.pumpWidget(
            RepositoryProvider<CoinsRepo>.value(
              value: _NoCoinsRepo(),
              child: MaterialApp(
                home: Scaffold(
                  body: SizedBox(
                    width: 360,
                    height: 500,
                    child: OrderbookTable(oneSide),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            tester.widget<Text>(find.byKey(const Key('orderbook-spread'))).data,
            endsWith(orderbookNoValue),
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 5));
          theme.mode = ThemeMode.dark;
        },
      );
    }
  });
}
