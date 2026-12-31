// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_form_columns.dart';
import 'package:web_dex/views/dex/simple/form/taker/coin_item/coin_group.dart';

Widget _columns(double width) => _columnsWithHeight(width, 800);

Widget _columnsWithHeight(double width, double height) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          height: height,
          // The Swap page scrolls as one, so the columns sit in one scroll.
          child: SingleChildScrollView(
            child: DexFormColumns(
              form: const SizedBox(key: Key('form'), height: 300),
              orderbook: const SizedBox(key: Key('orderbook'), height: 200),
              formScrollController: ScrollController(),
              orderbookScrollController: ScrollController(),
              formScrollKey: const Key('form-scroll'),
            ),
          ),
        ),
      ),
    ),
  );
}

void testDexFormColumns() {
  test('the order book sits beside the card only on wide screens', () {
    expect(DexFormColumns.isSideBySide(1400), isTrue);
    expect(DexFormColumns.isSideBySide(984), isTrue);
    expect(DexFormColumns.isSideBySide(900), isTrue);
    expect(DexFormColumns.isSideBySide(784), isTrue);
    expect(DexFormColumns.isSideBySide(783), isFalse);
    expect(DexFormColumns.isSideBySide(600), isFalse);
  });

  test('between 784 and 984 px both columns shrink in step', () {
    expect(DexFormColumns.sideBySideWidths(1200), (600.0, 360.0));
    expect(DexFormColumns.sideBySideWidths(984), (600.0, 360.0));
    expect(DexFormColumns.sideBySideWidths(784), (460.0, 300.0));
    final (form, book) = DexFormColumns.sideBySideWidths(884);
    expect(form + 24 + book, 884);
    expect(book, closeTo(330, 0.001));
  });

  testWidgets('wide screen: card and order book are one centered group', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_columns(1600));
    final form = tester.getRect(find.byKey(const Key('form')));
    final book = tester.getRect(find.byKey(const Key('orderbook')));

    expect(form.width, autradeSwapFormWidth);
    expect(book.width, autradeOrderbookWidth);
    expect(book.left, greaterThan(form.right));
    expect(book.top, form.top);

    final groupCenter = (form.left + book.right) / 2;
    expect(groupCenter, closeTo(1920 / 2, 1));
  });

  testWidgets('medium screen: the order book stays beside a smaller card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_columns(900));
    final form = tester.getRect(find.byKey(const Key('form')));
    final book = tester.getRect(find.byKey(const Key('orderbook')));

    expect(book.left, greaterThan(form.right));
    expect(form.width + 24 + book.width, closeTo(900, 0.5));
    expect(find.byKey(const Key('show-orderbook-link')), findsNothing);
  });

  testWidgets('narrow screen: order book goes below the card, with a link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_columnsWithHeight(700, 400));
    final form = tester.getRect(find.byKey(const Key('form')));
    final book = tester.getRect(find.byKey(const Key('orderbook')));

    expect(form.width, autradeSwapFormWidth);
    expect(book.top, greaterThan(form.bottom));
    expect(form.center.dx, closeTo(700 / 2, 1));

    final link = find.byKey(const Key('show-orderbook-link'));
    expect(link, findsOneWidget);
    final before = tester.getRect(find.byKey(const Key('orderbook'))).top;
    await tester.tap(link);
    await tester.pumpAndSettle();
    final after = tester.getRect(find.byKey(const Key('orderbook'))).top;
    expect(after, lessThan(before));
  });

  for (final size in const [
    Size(1366, 768),
    Size(1920, 1080),
    Size(390, 844),
  ]) {
    testWidgets('the whole swap page scrolls as one at '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              key: const Key('page'),
              child: Column(
                children: [
                  const SizedBox(key: Key('tabs'), height: 80),
                  DexFormColumns(
                    form: const SizedBox(key: Key('form'), height: 1200),
                    orderbook: const SizedBox(
                      key: Key('orderbook'),
                      height: 600,
                    ),
                    formScrollController: ScrollController(),
                    orderbookScrollController: ScrollController(),
                    formScrollKey: const Key('form-scroll'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // One scroll area for the page, none inside the form or order book.
      expect(find.byType(Scrollable), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('form'))).height, 1200);

      final tabsTop = tester.getRect(find.byKey(const Key('tabs'))).top;
      await tester.drag(find.byKey(const Key('page')), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const Key('tabs'))).top,
        lessThan(tabsTop),
      );
    });
  }

  testWidgets('a confirmation keeps a bounded height inside the page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BoundedConfirmation(
              child: SingleChildScrollView(
                child: SizedBox(key: Key('confirm'), height: 2000),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(BoundedConfirmation)).height,
      // AuTrade: the room under the top bar and above the bottom menu.
      lessThanOrEqualTo(768 - 100),
    );
  });

  testWidgets('an empty token shows a neutral placeholder', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EmptyCoinIcon())),
    );
    expect(find.byKey(const Key('empty-coin-icon')), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });
}
