import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/model/settings/market_maker_bot_settings.dart';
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
