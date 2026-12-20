import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/mm2/mm2_api/rpc/best_orders/best_orders.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/trading_status_banner.dart';
import 'package:web_dex/views/dex/simple/confirm/swap_confirm_notice.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_small_button.dart';
import 'package:web_dex/views/dex/simple/form/tables/table_utils.dart';

BestOrder _order(String coin) => BestOrder(
  price: Rational.one,
  maxVolume: Rational.one,
  minVolume: Rational.zero,
  coin: coin,
  address: const OrderAddress(
    addressType: AddressType.transparent,
    addressData: '',
  ),
  uuid: coin,
);

void testTradingStatus() {
  test('fees.json reports the same trading status as the build', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final status = json['trading_status'] as Map<String, dynamic>;
    expect(status['trading_enabled'], autradeTradingEnabled);
    expect(
      status['code'],
      autradeTradingEnabled ? 'trading_enabled' : 'trading_disabled',
    );
    expect(status['reason'], autradeTradingDisabledReason);
    expect((status['pairs'] as List).toSet(), autradePairs);
    expect(json['live'], autradeTradingEnabled);
  });

  test('llms.txt states the trading status in machine-readable lines', () {
    final text = File('web/llms.txt').readAsStringSync();
    expect(text, contains('status: trading_disabled'));
    expect(text, contains('reason: $autradeTradingDisabledReason'));
    expect(text, contains('trading_enabled: false'));
  });

  test('only BTC/USDC and ETH/USDC are AuTrade pairs', () {
    expect(isAutradePair('BTC-segwit', 'USDC-ERC20'), isTrue);
    expect(isAutradePair('USDC-ERC20', 'ETH'), isTrue);
    expect(isAutradePair('ETH', 'BTC-segwit'), isFalse);
  });

  test('selling ETH lists USDC and not BTC', () {
    final orders = [_order('USDC-ERC20'), _order('BTC-segwit')];
    final kept = keepAutradePairOrders('ETH', orders);
    expect(kept.map((o) => o.coin), ['USDC-ERC20']);
    expect(keepAutradePairOrders(null, orders), orders);
  });

  testWidgets('the banner shows while trading is off and hides once on', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: false)),
      ),
    );
    expect(find.byKey(const Key('trading-status-banner')), findsOneWidget);
    expect(find.byKey(const Key('trading-status-details')), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: true)),
      ),
    );
    expect(find.byKey(const Key('trading-status-banner')), findsNothing);
  });

  testWidgets('a small balance button still works with no login state', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: DexSmallButton('Max', (_) => taps++))),
    );
    await tester.tap(find.text('Max'));
    expect(taps, 1);
  });

  test('the 0.05% tier says it is not active yet wherever it shows', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final discount = json['discount'] as Map<String, dynamic>;
    expect(discount['live'], isFalse);
    expect(discount['status'], 'not_active');
    expect(discount['phase'], 'B');

    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(en['feeTiersAuProof'], contains('not active yet'));
    expect(en['auiFeesNotActive'], contains('not active yet'));

    for (final page in [
      'web/llms.txt',
      'web/fees/index.html',
      'web/agents/index.html',
    ]) {
      final text = File(page).readAsStringSync();
      expect(text, contains('not active yet'), reason: page);
    }
  });

  test('the loading screen shows the full logo and no third-party script', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('/icons/autrade_logo_full.jpg'));
    expect(File('web/icons/autrade_logo_full.jpg').existsSync(), isTrue);
    expect(html, isNot(contains('cloudflareinsights')));
  });

  testWidgets('the confirm notice covers refunds and keeping the app open', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SwapConfirmNotice.taker())),
    );
    expect(find.text(LocaleKeys.costBreakdownFeeNotRefunded), findsOneWidget);
    expect(find.text(LocaleKeys.auiKeepOpenTaker), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SwapConfirmNotice.maker())),
    );
    expect(find.text(LocaleKeys.auiMakerConfirmNotice), findsOneWidget);
  });
}
