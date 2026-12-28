// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/model/settings/market_maker_bot_settings.dart';
import 'package:web_dex/shared/ui/fit_label_width.dart';
import 'package:web_dex/views/autrade_info/trading_status_banner.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_view.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_inline_minimum.dart';
import 'package:web_dex/views/dex/simple/form/maker/maker_price_guard.dart';

const _prices = {'BTC-segwit': 100000.0, 'ETH': 3000.0, 'USDC-ERC20': 1.0};
double? _price(String coin) => _prices[coin];

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void testMakerGuards() {
  group('Offer price guard', () {
    test('warns over 10% and asks for a tick over 30% below market', () {
      expect(makerPriceRisk(null), MakerPriceRisk.none);
      expect(makerPriceRisk(25), MakerPriceRisk.none);
      expect(makerPriceRisk(-5), MakerPriceRisk.none);
      expect(makerPriceRisk(-10), MakerPriceRisk.none);
      expect(makerPriceRisk(-15), MakerPriceRisk.warn);
      expect(makerPriceRisk(-30), MakerPriceRisk.warn);
      expect(makerPriceRisk(-31), MakerPriceRisk.confirm);
      expect(makerPriceRisk(-99.99), MakerPriceRisk.confirm);
    });

    test('the offer button checks the price guard', () {
      final source = File(
        'lib/views/dex/simple/form/maker/maker_form_trade_button.dart',
      ).readAsStringSync();
      expect(source, contains('makerPriceAllowed(makerFormBloc)'));
    });
  });

  group('Inline trade minimum', () {
    test('before a quote the pair floor is the minimum', () {
      final r = DexInlineMinimum.evaluate(
        sellCoin: 'BTC-segwit',
        buyCoin: 'USDC-ERC20',
        sellAmount: 0.000001,
        usdPrice: _price,
      )!;
      expect(r.minimumUsd, 50);
      expect(r.allowsTrade, isFalse);
      expect(
        DexInlineMinimum.evaluate(
          sellCoin: 'ETH',
          buyCoin: 'USDC-ERC20',
          sellAmount: 0.01,
          usdPrice: _price,
        )!.minimumUsd,
        10,
      );
    });

    testWidgets('shows the minimum, and a warning below it', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const DexInlineMinimum(
            sellCoin: 'BTC-segwit',
            buyCoin: 'USDC-ERC20',
            sellAmount: null,
            usdPrice: _price,
          ),
        ),
      );
      expect(find.byKey(const Key('inline-minimum')), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const DexInlineMinimum(
            sellCoin: 'BTC-segwit',
            buyCoin: 'USDC-ERC20',
            sellAmount: 0.000001,
            usdPrice: _price,
          ),
        ),
      );
      expect(find.byKey(const Key('inline-minimum-below')), findsOneWidget);

      // No buy coin yet: the pair floor is unknown, so no minimum shows.
      await tester.pumpWidget(
        _wrap(
          const DexInlineMinimum(
            sellCoin: 'ETH',
            buyCoin: null,
            sellAmount: null,
            usdPrice: _price,
          ),
        ),
      );
      expect(find.byKey(const Key('inline-minimum')), findsNothing);
    });

    test('both forms show the inline minimum', () {
      for (final path in [
        'lib/views/dex/simple/form/maker/maker_form_content.dart',
        'lib/views/dex/simple/form/taker/taker_form_content.dart',
      ]) {
        expect(File(path).readAsStringSync(), contains('InlineMinimum()'));
      }
    });
  });

  group('Order book while trading is off', () {
    testWidgets('a calm message replaces the load error', (tester) async {
      await tester.pumpWidget(_wrap(const OrderbookNetworkOff()));
      expect(find.byKey(const Key('orderbook-network-off')), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
    });
  });

  group('Trading bot hidden in phase A', () {
    test('is not available, and an old saved "on" stays off', () {
      expect(autradeTradingBotAvailable, isFalse);
      final settings = MarketMakerBotSettings.fromJson({
        'is_market_maker_bot_enabled': true,
      });
      expect(settings.isMMBotEnabled, isFalse);
    });

    test('cannot start, and has no menu, setting or route', () {
      final checks = {
        'lib/bloc/market_maker_bot/market_maker_bot/market_maker_bot_repository.dart':
            '!autradeTradingBotAvailable',
        'lib/bloc/market_maker_bot/market_maker_bot/market_maker_bot_bloc.dart':
            '!autradeTradingBotAvailable',
        'lib/views/settings/widgets/general_settings/general_settings.dart':
            'autradeTradingBotAvailable &&',
        'lib/router/navigators/app_router_delegate.dart':
            '!autradeTradingBotAvailable',
        'lib/views/common/main_menu/main_menu_desktop.dart':
            'autradeTradingBotAvailable &&',
        'lib/views/common/main_menu/main_menu_bar_mobile.dart':
            'autradeTradingBotAvailable &&',
      };
      checks.forEach((path, needle) {
        expect(File(path).readAsStringSync(), contains(needle), reason: path);
      });
      for (final path in ['web/llms.txt', 'web/help/index.html']) {
        final text = File(path).readAsStringSync().toLowerCase();
        expect(text, isNot(contains('trading bot')), reason: path);
        expect(text, isNot(contains('market maker bot')), reason: path);
      }
    });
  });
}

void testFitLabelWidth() {
  testWidgets('buttons grow to fit a long translated label', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    );
    const style = TextStyle(fontSize: 12);
    final short = fitLabelWidth(ctx, 'Backup', style: style, min: 85);
    final long = fitLabelWidth(
      ctx,
      'Copia de seguridad',
      style: style,
      min: 85,
    );
    // Never below the old width, and wider for a longer label.
    expect(short, greaterThanOrEqualTo(85));
    expect(long, greaterThan(short));
    expect(fitLabelWidth(ctx, 'OK', style: style, min: 85), 85);
  });

  test('fixed widths are gone from the buttons that cut translations', () {
    for (final path in [
      'lib/views/settings/widgets/security_settings/seed_settings/backup_seed_notification.dart',
      'lib/views/wallet/coin_details/withdraw_form/widgets/fill_form/buttons/convert_address_button.dart',
      'lib/views/dex/entities_list/orders/order_cancel_button.dart',
      'lib/views/common/page_header/disable_coin_button.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('fitLabelWidth('),
        reason: path,
      );
    }
    expect(
      File(
        'lib/views/dex/simple/form/common/dex_small_button.dart',
      ).readAsStringSync(),
      contains('BoxConstraints(minWidth: 46)'),
    );
  });
}

void testPhoneBanner() {
  testWidgets('on a phone the preview banner is one short line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: false)),
      ),
    );
    final text = tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('trading-status-banner')),
            matching: find.byType(Text),
          )
          .first,
    );
    expect(text.maxLines, 1);
    expect(find.byKey(const Key('trading-status-details')), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: true)),
      ),
    );
    final realMoney = tester.widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('real-money-banner')),
            matching: find.byType(Text),
          )
          .first,
    );
    expect(realMoney.maxLines, 1);
  });

  test('wallet tabs scroll sideways on a phone', () {
    for (final path in [
      'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
      'lib/views/wallet/coin_details/coin_details_info/charts/animated_portfolio_charts.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('isScrollable: MediaQuery.sizeOf(context).width < 600'),
        reason: path,
      );
    }
  });
}

void testEthNodes() {
  test('ETH and USDC use nodes that answer from a browser', () {
    final config =
        jsonDecode(
              File(
                'sdk/packages/komodo_defi_framework/assets/config/coins_config.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    const expected = [
      'https://ethereum-rpc.publicnode.com',
      'https://eth.drpc.org',
      'https://1rpc.io/eth',
    ];
    final privacy = File('assets/legal/privacy-notice.md').readAsStringSync();
    for (final coin in ['ETH', 'USDC-ERC20']) {
      final nodes = ((config[coin] as Map)['nodes'] as List)
          .map((n) => (n as Map)['url'])
          .toList();
      expect(nodes, expected, reason: coin);
    }
    for (final host in [
      'ethereum-rpc.publicnode.com',
      'eth.drpc.org',
      '1rpc.io',
    ]) {
      expect(privacy, contains(host));
    }
    // LlamaRPC refuses browser requests (CORS), so it is not used.
    expect(privacy, isNot(contains('llamarpc')));
  });
}

void testMobileSettingsMenu() {
  test('phone Settings lists For AI agents and llms.txt, and scrolls', () {
    final source = File(
      'lib/views/settings/widgets/settings_menu/settings_menu.dart',
    ).readAsStringSync();
    expect(source, contains('SettingsMenuValue.agents'));
    expect(source, contains('_MobileLlmsItem()'));
    expect(source, contains("path: '/llms.txt'"));
    expect(source, contains('settings-menu-mobile-scroll'));
  });
}
