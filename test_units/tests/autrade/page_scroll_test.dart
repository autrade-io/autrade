// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:feedback/feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/services/feedback/feedback_edge_hit_fix.dart';
import 'package:web_dex/shared/ui/autrade_scroll_behavior.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/wallet/wallet_page/wallet_main/wallet_overview.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_form_columns.dart';

String _read(String path) => File(path).readAsStringSync();

final ScrollController _controller = ScrollController();

/// The site runs as a desktop web page, where the scrollbar takes the mouse.
final _web = TargetPlatformVariant.only(TargetPlatform.linux);

/// A narrow page with the app's gold scrollbar at the screen edge, inside
/// the bug report layer as in the app.
Widget _app({required bool withFix, TextDirection dir = TextDirection.ltr}) {
  final Widget feedback = BetterFeedback(
    child: MaterialApp(
      builder: (context, child) =>
          Directionality(textDirection: dir, child: child!),
      home: Scaffold(
        body: Scrollbar(
          controller: _controller,
          thumbVisibility: true,
          thickness: 6,
          child: SingleChildScrollView(
            controller: _controller,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(
                30,
                (i) => SizedBox(height: 100, child: Text('row $i')),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return withFix ? FeedbackEdgeHitFix(child: feedback) : feedback;
}

Future<double> _dragThumbAt(WidgetTester tester, double x) async {
  _controller.jumpTo(0);
  await tester.pump(const Duration(milliseconds: 100));
  final gesture = await tester.startGesture(
    Offset(x, 40),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump(const Duration(milliseconds: 100));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
  return _controller.offset;
}

Future<void> _narrow(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(500, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await tester.pump(const Duration(milliseconds: 100));
}

/// Tests for the page scrollbar and the swap confirmations, from the notes
/// on test 3 (Dec 31).
void testPageScroll() {
  group('Presses at the screen edge in a narrow window', () {
    testWidgets('without the fix the report layer swallows the edge', (
      tester,
    ) async {
      await _narrow(tester, _app(withFix: false));
      // The thumb is drawn at about x 492 to 498, inside the dead 8 px.
      expect(await _dragThumbAt(tester, 495), 0);
    }, variant: _web);

    testWidgets('the gold scrollbar at the edge can be dragged', (
      tester,
    ) async {
      await _narrow(tester, _app(withFix: true));
      expect(await _dragThumbAt(tester, 495), greaterThan(0));
    }, variant: _web);

    testWidgets('in Hebrew and Arabic the scrollbar on the left works too', (
      tester,
    ) async {
      await _narrow(tester, _app(withFix: true, dir: TextDirection.rtl));
      expect(await _dragThumbAt(tester, 5), greaterThan(0));
    }, variant: _web);

    testWidgets('the mouse wheel still scrolls the page', (tester) async {
      await _narrow(tester, _app(withFix: true));
      _controller.jumpTo(0);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(const Offset(250, 300)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
      await tester.pumpAndSettle();
      expect(_controller.offset, 300);
    }, variant: _web);

    test('presses away from the edges are not moved', () {
      final box = RenderFeedbackEdgeHitFix(8);
      box.layout(const BoxConstraints.tightFor(width: 500, height: 700));
      expect(box.hitPoint(const Offset(250, 10)), const Offset(250, 10));
      expect(box.hitPoint(const Offset(495, 10)).dx, 491.5);
      expect(box.hitPoint(const Offset(2, 10)).dx, 8.5);
    });

    test('the app wraps the report layer with the fix', () {
      final src = _read('lib/services/feedback/app_feedback_wrapper.dart');
      expect(
        src.indexOf('FeedbackEdgeHitFix('),
        lessThan(src.indexOf('BetterFeedback(')),
      );
    });
  });

  group('Swap confirmations keep their buttons in view', () {
    for (final path in [
      'lib/views/dex/simple/confirm/maker_order_confirmation.dart',
      'lib/views/dex/simple/confirm/taker_order_confirmation.dart',
    ]) {
      test('buttons sit below the scrolling details: $path', () {
        final src = _read(path);
        final scrollEnd = src.indexOf('_buildError(),');
        final buttons = src.indexOf('_buildButtons(', scrollEnd);
        expect(scrollEnd, greaterThan(0));
        expect(buttons, greaterThan(scrollEnd));
        // The scroll view closes before the buttons start.
        final between = src.substring(scrollEnd, buttons);
        expect(between, contains('const SizedBox(height: 12),'));
        expect(between.split('),').length, greaterThanOrEqualTo(5));
        expect(src, contains('child: DexScrollbar('));
      });
    }

    testWidgets('the confirmation fits in the room under the top bar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(500, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BoundedConfirmation(child: SizedBox(height: 5000)),
            ),
          ),
        ),
      );
      final size = tester.getSize(find.byType(BoundedConfirmation));
      expect(size.height, lessThanOrEqualTo(700));
      expect(size.height, greaterThanOrEqualTo(420));
    });
  });
}

/// Tests for the gold page titles on Wallet and Swap (Dec 31).
void testWorkPageTitles() {
  group('Gold titles on the Wallet and Swap pages', () {
    testWidgets('the compact title is smaller than the full one', (
      tester,
    ) async {
      Future<double> fontSize({required bool compact}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                child: AuTitleBar(title: 'Swap', compact: compact),
              ),
            ),
          ),
        );
        return tester
            .widget<SelectableText>(find.byType(SelectableText))
            .style!
            .fontSize!;
      }

      final full = await fontSize(compact: false);
      final compact = await fontSize(compact: true);
      expect(compact, lessThan(full));
      expect(find.byKey(const Key('au-title-bar')), findsOneWidget);
    });

    test('the Swap page shows "Swap" in the gold style on every tab', () {
      final src = _read('lib/views/dex/dex_page.dart');
      expect(
        src,
        contains('AuTitleBar(title: LocaleKeys.swap.tr(), compact: true)'),
      );
      // Both the Swap tab and the other tabs put it above the tab bar.
      expect('const _SwapTitle(),'.allMatches(src).length, 2);
    });

    test('the Wallet page shows "Wallet" in the gold style', () {
      final src = _read(
        'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
      );
      expect(src, contains("key: const Key('wallet-page-title')"));
      expect(src, contains('title: LocaleKeys.wallet.tr(),'));
      expect(src, contains('compact: true'));
      // The phone header no longer repeats the name above the gold title.
      expect(src, contains("const PageHeader(title: '')"));
    });

    test(
      'the cumulative investment and profit cards are hidden by one switch',
      () {
        expect(autradeShowHistoryCards, isFalse);
        final src = _read(
          'lib/views/wallet/wallet_page/wallet_main/wallet_overview.dart',
        );
        final gate = src.indexOf('if (autradeShowHistoryCards) ...[');
        expect(gate, greaterThan(0));
        // Both cards sit behind the switch; the balance card does not.
        expect(
          src.indexOf("Key('overview-all-time-investment')"),
          greaterThan(gate),
        );
        expect(
          src.indexOf("Key('overview-all-time-profit')"),
          greaterThan(gate),
        );
        expect(src.indexOf("Key('overview-current-value')"), lessThan(gate));
      },
    );

    test(
      'the Portfolio Growth and Profit & Loss tabs are hidden by the same '
      'switch (Jan 1)',
      () {
        final src = _read(
          'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
        );
        // A connected wallet has one tab (assets) while the switch is off,
        // and three when it is on; a visitor keeps assets + statistics.
        expect(
          src,
          contains('authenticated ? (autradeShowHistoryCards ? 3 : 1) : 2'),
        );
        expect('_tabCount(authenticated)'.allMatches(src).length, 2);
        // Both tab labels sit behind the switch.
        final gate = src.indexOf('else if (autradeShowHistoryCards) ...[');
        expect(gate, greaterThan(0));
        expect(
          src.indexOf('LocaleKeys.portfolioGrowth.tr()'),
          greaterThan(gate),
        );
        expect(src.indexOf('LocaleKeys.profitAndLoss.tr()'), greaterThan(gate));
        // With a single tab there is no tab bar at all.
        final bar = src.indexOf('SliverPersistentHeader(');
        expect(
          src.lastIndexOf('if (_tabController.length > 1)', bar),
          greaterThan(bar - 120),
        );
        // No tap can jump to a tab that is not shown.
        expect('_tabController.animateTo('.allMatches(src).length, 1);
        expect(
          src,
          contains(
            'if (index < _tabController.length) '
            '_tabController.animateTo(index);',
          ),
        );
        expect(src, contains('onPortfolioGrowthPressed: () => _goToTab(1)'));
        expect(
          src,
          contains('onPortfolioProfitLossPressed: () => _goToTab(2)'),
        );
        // Switching wallet or logging out starts again on the first tab.
        expect(src, contains('_activeTabIndex = 0;'));
      },
    );

    test(
      "each coin's page hides Growth and Profit & Loss with the same switch "
      '(Jan 1)',
      () {
        final src = _read(
          'lib/views/wallet/coin_details/coin_details_info/coin_details_info.dart',
        );
        // Both places (desktop and phone) put the chart tabs behind it.
        final uses = '_CoinDetailsMarketMetricsTabBar(coin: coin),';
        expect(uses.allMatches(src).length, 2);
        var from = 0;
        for (var i = 0; i < 2; i++) {
          final use = src.indexOf(uses, from);
          final gate = src.lastIndexOf('if (autradeShowHistoryCards) ...[', use);
          expect(gate, greaterThan(0));
          expect(use - gate, lessThan(120), reason: 'use $i');
          from = use + 1;
        }
        // Nothing is loaded for the hidden charts.
        final init = src.indexOf('void initState()');
        final stop = src.indexOf('if (!autradeShowHistoryCards) return;', init);
        expect(stop, greaterThan(init));
        expect(stop, lessThan(src.indexOf('PortfolioGrowthLoadRequested(')));
        expect(
          stop,
          lessThan(src.indexOf('ProfitLossPortfolioChartLoadRequested(')),
        );
      },
    );

    test(
      'a visitor keeps the Statistics tab: it shows market prices, not '
      'wallet history',
      () {
        final wallet = _read(
          'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
        );
        expect(wallet, contains('Tab(text: LocaleKeys.statistics.tr())'));
        expect(wallet, contains('child: PriceChartPage(),'));
        final bloc = _read(
          'lib/bloc/cex_market_data/price_chart/price_chart_bloc.dart',
        );
        expect(bloc, contains('_sdk.marketData.fiatPriceHistory('));
        expect(bloc, isNot(contains('PortfolioGrowth')));
        expect(bloc, isNot(contains('ProfitLoss')));
      },
    );

    // Jan 1 (0.2.1): in Hebrew the scrollbar's gold bar sat on top of the
    // Wallet cards. The gap now goes on the bar's side in both directions.
    for (final dir in [TextDirection.ltr, TextDirection.rtl]) {
      testWidgets('the scrollbar keeps its gap on its own side ($dir)', (
        tester,
      ) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: dir,
              child: Center(
                child: SizedBox(
                width: 400,
                height: 300,
                child: DexScrollbar(
                  scrollController: controller,
                  child: ListView(
                    controller: controller,
                    children: [
                      Container(
                        key: const Key('scroll-content'),
                        height: 1000,
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final box = tester.getRect(find.byType(DexScrollbar));
        final rect = tester.getRect(find.byKey(const Key('scroll-content')));
        if (dir == TextDirection.rtl) {
          expect(rect.left - box.left, 10, reason: 'gap on the left, by the bar');
          expect(rect.right, box.right);
        } else {
          expect(rect.left, box.left);
          expect(box.right - rect.right, 10, reason: 'gap on the right, by the bar');
        }
      });
    }

    // Jan 1 (0.2.1): in a narrow desktop window the pages' cards reach the
    // edge, and the bar Flutter adds sat on them. The app's scroll behavior
    // keeps a gap on the bar's side wherever Flutter draws a bar.
    Future<(Rect, Rect)> pumpList(
      WidgetTester tester,
      TextDirection dir, {
      Axis axis = Axis.vertical,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AuTradeScrollBehavior(),
          home: Directionality(
            textDirection: dir,
            child: Center(
              child: SizedBox(
                width: 390,
                height: 300,
                child: ListView(
                  key: const Key('narrow-list'),
                  scrollDirection: axis,
                  children: [
                    SizedBox(
                      key: const Key('narrow-card'),
                      width: 2000,
                      height: 2000,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return (
        tester.getRect(find.byKey(const Key('narrow-list'))),
        tester.getRect(find.byKey(const Key('narrow-card'))),
      );
    }

    for (final dir in [TextDirection.rtl, TextDirection.ltr]) {
      testWidgets('narrow desktop window: cards keep clear of the bar ($dir)', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          final (list, card) = await pumpList(tester, dir);
          if (dir == TextDirection.rtl) {
            expect(card.left - list.left, AuTradeScrollBehavior.barGap);
          } else {
            expect(list.right - card.right, AuTradeScrollBehavior.barGap);
          }
          expect(find.byType(Scrollbar), findsOneWidget);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    testWidgets('a phone gets no bar and no gap; sideways lists no gap', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final (list, card) = await pumpList(tester, TextDirection.rtl);
        expect(card.left, list.left);
        expect(card.right, list.right);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final (list, card) = await pumpList(
          tester,
          TextDirection.rtl,
          axis: Axis.horizontal,
        );
        expect(card.top, list.top);
        expect(card.bottom, list.bottom);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('the app uses the AuTrade scroll behavior', () {
      final src = _read('lib/bloc/app_bloc_root.dart');
      expect(src, contains('scrollBehavior: const AuTradeScrollBehavior(),'));
    });

    test("the coin page's scrollbar runs beside its card, not inside", () {
      final src = _read(
        'lib/views/wallet/coin_details/coin_details_info/coin_details_info.dart',
      );
      final bar = src.indexOf('return DexScrollbar(');
      final card = src.indexOf("key: const Key('coin-details-desktop-card')");
      expect(bar, greaterThan(0));
      expect(card, greaterThan(bar));
      expect(card - bar, lessThan(200));
    });

    testWidgets('one card on a phone shows no page dots', (tester) async {
      Future<int> dots(int cards) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatisticsCarousel(
                cards: List.generate(cards, (i) => Text('card $i')),
              ),
            ),
          ),
        );
        return find.byType(AnimatedContainer).evaluate().length;
      }

      expect(await dots(1), 0);
      expect(await dots(3), 3);
    });

    test('Wallet and Swap are named in all 8 languages', () {
      for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final text = _read('assets/translations/$lang.json');
        expect(text, contains('"wallet": "'), reason: lang);
        expect(text, contains('"swap": "'), reason: lang);
      }
      // The Hebrew names are the menu's own (\u05d0\u05e8\u05e0\u05e7 and
      // \u05d4\u05d7\u05dc\u05e4\u05d4), so no Hebrew sits in code.
      final he = _read('assets/translations/he.json');
      expect(he, contains('"wallet": "\u05d0\u05e8\u05e0\u05e7"'));
      expect(he, contains('"swap": "\u05d4\u05d7\u05dc\u05e4\u05d4"'));
    });
  });
}
