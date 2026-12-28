// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/my_orders/my_order.dart';
import 'package:web_dex/model/swap.dart';
import 'package:web_dex/services/swap_leave_guard/swap_leave_guard.dart';
import 'package:web_dex/shared/utils/utils.dart' show abbr2Ticker;
import 'package:web_dex/views/autrade_info/au_hold_card.dart';
import 'package:web_dex/views/autrade_info/trading_status_banner.dart';

String _read(String path) => File(path).readAsStringSync();

const _langs = ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he'];

Map<String, dynamic> _lang(String l) =>
    jsonDecode(_read('assets/translations/$l.json')) as Map<String, dynamic>;

/// A swap with [events] (their types only); success and error lists as KDF
/// gives them for a taker swap.
Swap _swap(
  String uuid,
  List<String> events, {
  String makerCoin = 'ETH-ERC20',
  String takerCoin = 'BTC-segwit',
}) => Swap(
  type: TradeSide.taker,
  uuid: uuid,
  myOrderUuid: uuid,
  events: [
    for (final e in events)
      SwapEventItem(timestamp: 1, event: SwapEvent(type: e, data: null)),
  ],
  makerAmount: Rational.one,
  makerCoin: makerCoin,
  takerAmount: Rational.one,
  takerCoin: takerCoin,
  gui: 'test',
  mmVersion: '1',
  successEvents: const ['Started', 'Negotiated', 'Finished'],
  errorEvents: const ['StartFailed', 'NegotiateFailed', 'TakerPaymentRefunded'],
  recoverable: false,
);

void testUiBatch1224() {
  group('UI batch Dec 24', () {
    test('new texts exist in all 8 languages, with no gaps', () {
      final en = _lang('en');
      for (final l in _langs) {
        final map = _lang(l);
        expect(map.keys.toSet(), en.keys.toSet(), reason: '$l key set');
        for (final key in [
          'auiHoldCantSend',
          'auiHoldAdvanced',
          'auiSwapDoneInWallet',
          'auiSwapKeepTabOpen',
        ]) {
          final text = map[key] as String?;
          expect(text, isNotNull, reason: '$l $key');
          expect(text!.trim(), isNotEmpty, reason: '$l $key');
        }
        // One placeholder: the coin's ticker.
        expect(
          '{}'.allMatches(map['auiSwapDoneInWallet'] as String).length,
          1,
          reason: '$l auiSwapDoneInWallet',
        );
        // AurumCoin keeps its capital C.
        expect(map['auiHoldCantSend'], contains('AurumCoin'), reason: l);
        expect(map['auiHoldCantSend'], isNot(contains('Aurumcoin')));
      }
      expect(en['auiHoldCantSend'], startsWith("AuTrade can't send AU yet."));
      expect(en['auiHoldAdvanced'], 'For advanced users');
      expect(
        en['auiSwapKeepTabOpen'],
        'Keep this tab open until the swap finishes.',
      );
      expect(en['auiSwapDoneInWallet'], contains('tap Send'));
    });

    test('"instead" is gone from the AurumCoin wallet line', () {
      expect(_lang('en')['auiHoldOtherText'], isNot(contains('instead')));
      expect(_lang('de')['auiHoldOtherText'], isNot(contains('stattdessen')));
      expect(_lang('fr')['auiHoldOtherText'], isNot(contains('plutôt')));
      expect(
        _lang('en')['auiHoldOtherText'],
        'If you already hold AU in an AurumCoin wallet, prove that address '
        'with the three steps below.',
      );
    });

    test('the key path stays, but only behind the advanced row', () {
      final src = _read('lib/views/autrade_info/au_hold_card.dart');
      expect(src, contains('auiHoldCantSend'));
      expect(
        src,
        contains('AuHoldAdvanced(text: LocaleKeys.auiHoldRecovery.tr())'),
      );
      expect(src, isNot(contains('Text(LocaleKeys.auiHoldRecovery.tr()')));
      expect(_lang('en')['auiHoldRecovery'], contains("m/44'/7979'/0'/0/0"));
    });

    testWidgets('the advanced row starts closed and opens on a tap', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: AuHoldAdvanced(text: 'path steps')),
        ),
      );
      expect(find.text(LocaleKeys.auiHoldAdvanced), findsOneWidget);
      expect(find.text('path steps'), findsNothing);
      await tester.tap(find.text(LocaleKeys.auiHoldAdvanced));
      await tester.pumpAndSettle();
      expect(find.text('path steps'), findsOneWidget);
    });

    test('an unfinished swap is active; finished or failed ones are not', () {
      expect(SwapLeaveGuard.anyActive(const []), isFalse);
      expect(SwapLeaveGuard.anyActive([_swap('a', ['Started'])]), isTrue);
      expect(SwapLeaveGuard.anyActive([_swap('a', const [])]), isTrue);
      expect(
        SwapLeaveGuard.anyActive([
          _swap('a', ['Started', 'Negotiated', 'Finished']),
        ]),
        isFalse,
      );
      expect(
        SwapLeaveGuard.anyActive([
          _swap('a', ['Started', 'NegotiateFailed']),
        ]),
        isFalse,
      );
      expect(
        SwapLeaveGuard.anyActive([
          _swap('a', ['Started', 'Negotiated', 'Finished']),
          _swap('b', ['Started', 'Negotiated']),
        ]),
        isTrue,
      );
    });

    test('the leave warning turns on during a swap and off after it', () async {
      final calls = <bool>[];
      SwapLeaveGuard.applyWarning = calls.add;
      addTearDown(() async {
        await SwapLeaveGuard.reset();
      });
      SwapLeaveGuard.update(const []);
      expect(calls, isEmpty, reason: 'no swap: nothing to warn about');
      expect(SwapLeaveGuard.active.value, isFalse);

      SwapLeaveGuard.update([_swap('a', ['Started'])]);
      expect(calls, [true]);
      expect(SwapLeaveGuard.active.value, isTrue);

      // Same state again: no second call.
      SwapLeaveGuard.update([_swap('a', ['Started', 'Negotiated'])]);
      expect(calls, [true]);

      SwapLeaveGuard.update([
        _swap('a', ['Started', 'Negotiated', 'Finished']),
      ]);
      expect(calls, [true, false]);
      expect(SwapLeaveGuard.active.value, isFalse);

      // A wallet change empties the list: off stays off.
      SwapLeaveGuard.update(const []);
      expect(calls, [true, false]);
    });

    test('the guard follows the trading bloc stream', () async {
      final calls = <bool>[];
      SwapLeaveGuard.applyWarning = calls.add;
      addTearDown(() async {
        await SwapLeaveGuard.reset();
      });
      final ctrl = StreamController<List<Swap>>.broadcast();
      SwapLeaveGuard.watch(ctrl.stream);
      ctrl.add([_swap('a', ['Started'])]);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [true]);
      ctrl.add(const []);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [true, false]);
      await ctrl.close();
    });

    test('no warning is set at start-up any more', () {
      expect(
        _read('lib/sdk/widgets/window_close_handler.dart'),
        isNot(contains('showMessageBeforeUnload(')),
      );
      expect(
        _read('lib/views/main_layout/main_layout.dart'),
        isNot(contains('showMessageBeforeUnload(')),
      );
      expect(
        _read('lib/bloc/app_bloc_root.dart'),
        contains('SwapLeaveGuard.watch(tradingEntitiesBloc.outSwaps)'),
      );
      final web = _read('lib/shared/utils/window/window_web.dart');
      expect(web, contains('web.window.onbeforeunload = null'));
      for (final f in ['window_native.dart', 'window_stub.dart']) {
        expect(
          _read('lib/shared/utils/window/$f'),
          contains('void setLeaveWarning(bool on, String message)'),
        );
      }
      expect(
        _read('lib/views/main_layout/main_layout.dart'),
        contains('const ActiveSwapBanner()'),
      );
    });

    testWidgets('the keep-tab-open line shows only during a swap, on the web', (
      tester,
    ) async {
      SwapLeaveGuard.applyWarning = (_) {};
      addTearDown(() async {
        await SwapLeaveGuard.reset();
      });
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ActiveSwapBanner(web: true))),
      );
      expect(find.byKey(const Key('active-swap-banner')), findsNothing);

      SwapLeaveGuard.update([_swap('a', ['Started'])]);
      await tester.pump();
      expect(find.byKey(const Key('active-swap-banner')), findsOneWidget);
      expect(find.text(LocaleKeys.auiSwapKeepTabOpen), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ActiveSwapBanner(web: false))),
      );
      expect(find.byKey(const Key('active-swap-banner')), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ActiveSwapBanner(web: true))),
      );
      SwapLeaveGuard.update(const []);
      await tester.pump();
      expect(find.byKey(const Key('active-swap-banner')), findsNothing);
    });

    test('the after-swap line names the coin received, for each pair', () {
      final src = _read('lib/views/dex/entity_details/swap/swap_details.dart');
      expect(src, contains('if (swapStatus.isSuccessful)'));
      expect(src, contains('swap-done-in-wallet-note'));
      // Taker sold BTC and received ETH.
      final buyEth = _swap('a', ['Started', 'Negotiated', 'Finished']);
      expect(buyEth.buyCoin, 'ETH-ERC20');
      // Received BTC (segwit) and USDC show as their tickers.
      final buyBtc = _swap(
        'b',
        ['Finished'],
        makerCoin: 'BTC-segwit',
        takerCoin: 'ETH-ERC20',
      );
      final buyUsdc = _swap(
        'c',
        ['Finished'],
        makerCoin: 'USDC-ERC20',
        takerCoin: 'ETH-ERC20',
      );
      expect(
        [buyEth, buyBtc, buyUsdc].map((s) => abbr2Ticker(s.buyCoin)),
        ['ETH', 'BTC', 'USDC'],
      );
      expect(src, contains('abbr2Ticker(swap.buyCoin)'));
    });

    test('help rows and Report a bug show once on a computer', () {
      final settings = _read(
        'lib/views/settings/widgets/settings_menu/settings_menu.dart',
      );
      final side = _read('lib/views/common/main_menu/info_links.dart');
      expect(settings, contains('final noSideMenu = !isDesktop;'));
      for (final item in ['feedback', 'terms', 'help', 'fees', 'agents']) {
        expect(
          settings,
          contains('if (noSideMenu) SettingsMenuValue.$item,'),
          reason: item,
        );
      }
      // The AU discount page is not in the side menu, so it stays listed.
      expect(settings, contains('          SettingsMenuValue.auDiscount,'));
      // Every row taken out of the list on a computer is in the side menu.
      for (final key in [
        'info-link-help',
        'info-link-fees',
        'info-link-agents',
        'info-link-terms',
      ]) {
        expect("'$key'".allMatches(side).length, 1, reason: key);
      }
      expect("'info-link-report'".allMatches(side).length, 1);
    });
  });
}
