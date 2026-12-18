import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_form_columns.dart';
import 'package:web_dex/views/dex/simple/form/taker/coin_item/coin_group.dart';

Widget _columns(double width) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          height: 800,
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
  );
}

void testDexFormColumns() {
  test('the order book sits beside the card only on wide screens', () {
    expect(DexFormColumns.isSideBySide(1400), isTrue);
    expect(DexFormColumns.isSideBySide(984), isTrue);
    expect(DexFormColumns.isSideBySide(983), isFalse);
    expect(DexFormColumns.isSideBySide(600), isFalse);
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

  testWidgets('narrow screen: order book goes below the card', (tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_columns(900));
    final form = tester.getRect(find.byKey(const Key('form')));
    final book = tester.getRect(find.byKey(const Key('orderbook')));

    expect(form.width, autradeSwapFormWidth);
    expect(book.top, greaterThan(form.bottom));
    expect(form.center.dx, closeTo(900 / 2, 1));
  });

  testWidgets('an empty token shows a neutral placeholder', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EmptyCoinIcon())),
    );
    expect(find.byKey(const Key('empty-coin-icon')), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });
}
