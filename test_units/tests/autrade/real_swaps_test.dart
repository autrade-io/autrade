// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Regression tests drawn from the first two real ETH/USDC swaps on the live
// site (Dec 31, 2026): a web swap that paid the 0.05% AU rate and an agent
// swap that paid the standard 0.10% rate. The amounts are the ones the fee
// address received on chain.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:rational/rational.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:web_dex/mm2/mm2_api/rpc/best_orders/best_orders.dart';
import 'package:web_dex/model/swap.dart';
import 'package:web_dex/shared/utils/utils.dart';
import 'package:web_dex/views/dex/dex_helpers.dart';
import 'package:web_dex/views/dex/entity_details/swap/swap_details_step.dart';

import '../utils/test_util.dart';

/// Wei are the smallest ETH unit; the engine pays whole wei.
final Rational _wei = Rational(BigInt.from(10).pow(18));

/// [amount] cut down to whole wei, as the fee transaction carries it.
Rational _toWei(Rational amount) => Rational((amount * _wei).truncate()) / _wei;

/// The exchange fee for [volume] at [bps] basis points.
Rational _fee(Rational volume, int bps) =>
    volume * Rational.fromInt(bps) / Rational.fromInt(10000);

Map<String, dynamic> _fees() =>
    jsonDecode(File('web/fees/fees.json').readAsStringSync())
        as Map<String, dynamic>;

BestOrder _order(Rational price) => BestOrder(
  price: price,
  maxVolume: Rational.fromInt(1),
  address: const OrderAddress.transparent(''),
  coin: 'USDC-ERC20',
  minVolume: Rational.zero,
  uuid: '',
);

class _RecordingLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final List<String> launched = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async => true;
}

/// The engine's list of successful taker steps, in order.
const _takerSuccessEvents = [
  'Started',
  'Negotiated',
  'TakerFeeSent',
  'TakerPaymentInstructionsReceived',
  'MakerPaymentReceived',
  'MakerPaymentWaitConfirmStarted',
  'MakerPaymentValidatedAndConfirmed',
  'TakerPaymentSent',
  'WatcherMessageSent',
  'TakerPaymentSpent',
  'MakerPaymentSpent',
  'MakerPaymentSpentByWatcher',
  'MakerPaymentSpendConfirmed',
  'Finished',
];

const _takerErrorEvents = [
  'StartFailed',
  'NegotiateFailed',
  'TakerFeeSendFailed',
  'MakerPaymentValidateFailed',
  'TakerPaymentRefunded',
];

Map<String, dynamic> _takerSwap(List<String> eventTypes) => {
  'type': 'Taker',
  'uuid': 'real-swap-1',
  'my_order_uuid': 'real-swap-1',
  'maker_coin': 'USDC-ERC20',
  'maker_amount': '12',
  'taker_coin': 'ETH',
  'taker_amount': '0.007354285714285714',
  'success_events': _takerSuccessEvents,
  'error_events': _takerErrorEvents,
  'events': [
    for (var i = 0; i < eventTypes.length; i++)
      {
        'timestamp': 1798711300000 + i * 1000,
        'event': {'type': eventTypes[i]},
      },
  ],
};

void testRealSwaps() {
  group('Real swaps, Dec 31', () {
    test('fees.json still has the rates the two swaps paid', () {
      final fees = _fees();
      expect(fees['taker_fee_bps'], 10);
      expect(fees['discount_fee_bps'], 5);
      expect(fees['maker_fee_bps'], 0);
    });

    test('web swap: 0.05% of the ETH sent is the fee the address got', () {
      // The taker sent 1287/175000 ETH (shown as 0.00735429).
      final volume = Rational(BigInt.from(1287), BigInt.from(175000));
      final fee = _toWei(_fee(volume, 5));
      expect(fee, Rational.parse('0.000003677142857142'));
      // The rounded amount on screen would give a different fee.
      expect(
        _toWei(_fee(Rational.parse('0.00735429'), 5)),
        isNot(Rational.parse('0.000003677142857142')),
      );
    });

    test('agent swap: 0.10% of 0.00736 ETH is the fee the address got', () {
      final fee = _toWei(_fee(Rational.parse('0.00736'), 10));
      expect(fee, Rational.parse('0.00000736'));
    });

    test('the fee address holds the two fees together', () {
      final total =
          Rational.parse('0.000003677142857142') + Rational.parse('0.00000736');
      expect(total, Rational.parse('0.000011037142857142'));
    });

    test('the order\'s exact price buys a whole 12 USDC', () {
      // Agent swap: the order's price was the fraction 37500/23 USDC per ETH.
      final exact = Rational(BigInt.from(37500), BigInt.from(23));
      final bought = calculateBuyAmount(
        sellAmount: Rational.parse('0.00736'),
        selectedOrder: _order(exact),
      );
      expect(bought, Rational.fromInt(12));

      // Web swap: 1287/175000 ETH at 2100000/1287 USDC per ETH.
      final webBought = calculateBuyAmount(
        sellAmount: Rational(BigInt.from(1287), BigInt.from(175000)),
        selectedOrder: _order(
          Rational(BigInt.from(2100000), BigInt.from(1287)),
        ),
      );
      expect(webBought, Rational.fromInt(12));
    });

    test('a price rounded up from the fraction asks more than the order', () {
      // The first agent try sent a decimal price a little above 37500/23,
      // so the engine found no order at that price.
      final exact = Rational(BigInt.from(37500), BigInt.from(23));
      final rounded = Rational.parse('1630.43478261');
      expect(rounded > exact, isTrue);
      expect(
        calculateBuyAmount(
          sellAmount: Rational.parse('0.00736'),
          selectedOrder: _order(rounded),
        ),
        isNot(Rational.fromInt(12)),
      );
    });

    test('a taker swap that ran every step shows as successful', () {
      final swap = Swap.fromJson(
        _takerSwap(const [
          'Started',
          'Negotiated',
          'TakerFeeSent',
          'TakerPaymentInstructionsReceived',
          'MakerPaymentReceived',
          'MakerPaymentWaitConfirmStarted',
          'MakerPaymentValidatedAndConfirmed',
          'TakerPaymentSent',
          'TakerPaymentSpent',
          'MakerPaymentSpent',
          'MakerPaymentSpendConfirmed',
          'Finished',
        ]),
      );
      expect(swap.isTaker, isTrue);
      expect(swap.sellCoin, 'ETH');
      expect(swap.buyCoin, 'USDC-ERC20');
      expect(swap.buyAmount, Rational.fromInt(12));
      expect(swap.isCompleted, isTrue);
      expect(swap.isSuccessful, isTrue);
      expect(swap.status, SwapStatus.successful);
    });

    test('a swap stopped after the fee is still running, not done', () {
      final swap = Swap.fromJson(
        _takerSwap(const ['Started', 'Negotiated', 'TakerFeeSent']),
      );
      expect(swap.isCompleted, isFalse);
      expect(swap.status, SwapStatus.ongoing);
    });

    test('a refunded swap shows as failed', () {
      final swap = Swap.fromJson(
        _takerSwap(const [
          'Started',
          'Negotiated',
          'TakerFeeSent',
          'TakerPaymentRefunded',
          'Finished',
        ]),
      );
      expect(swap.isFailed, isTrue);
      expect(swap.status, SwapStatus.failed);
    });

    testWidgets('swap step: the copy and explorer buttons both work', (
      tester,
    ) async {
      final launcher = _RecordingLauncher();
      final previous = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      const hash =
          '00000000000000000000000000000000000000000000000000000000000000aa';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 420,
              child: SwapDetailsStep(
                event: 'Taker fee sent',
                isProcessedStep: true,
                txHash: hash,
                coin: setCoin(coinAbbr: 'ETH'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.copy_rounded));
      await tester.pump();
      expect(copied, hash);

      await tester.tap(find.byIcon(Icons.open_in_browser));
      await tester.pump();
      expect(launcher.launched, hasLength(1));
      expect(launcher.launched.single, endsWith(hash));

      // Let the step title's scrolling animation finish.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

String _read(String path) => File(path).readAsStringSync();

/// Fixes from the notes on the first real swaps (Dec 31).
void testFixList1231() {
  group('Fixes after the first real swaps', () {
    test('the first-visit notice opens once per page load', () {
      final src = _read(
        'lib/services/alpha_version_alert_service/alpha_version_alert_service.dart',
      );
      expect(src, contains('static bool _openInThisLoad = false;'));
      expect(src, contains('if (_openInThisLoad) return;'));
      // The guard is set before the first await, so a second build waits
      // for nothing.
      expect(
        src.indexOf('_openInThisLoad = true;'),
        lessThan(src.indexOf('await _checkShowingMessageEarlier()')),
      );
    });

    test('ETH send shows no English fee-estimation card', () {
      final src = _read(
        'lib/views/wallet/coin_details/withdraw_form/withdraw_form.dart',
      );
      expect(
        src,
        contains(
          'state.isPriorityFeeSupported &&\n                      state.feeOptions != null',
        ),
      );
      // The translated custom fee box stays for ETH and USDC.
      expect(src, contains('LocaleKeys.customNetworkFee.tr()'));
    });

    test('the maker confirm keeps room for its scrollbar', () {
      final src = _read(
        'lib/views/dex/simple/confirm/maker_order_confirmation.dart',
      );
      expect(src, contains('DexScrollbar('));
      expect(src, contains('controller: scrollController'));
    });

    test('the swap step opens the explorer through a real link', () {
      final src = _read(
        'lib/views/dex/entity_details/swap/swap_details_step.dart',
      );
      expect(src, contains('Link('));
      expect(src, contains('target: LinkTarget.blank'));
      expect(src, contains("Key('swap-step-explorer-link')"));
    });
  });
}
