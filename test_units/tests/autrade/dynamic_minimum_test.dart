// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/autrade/dynamic_minimum.dart';

const _prices = {'BTC-segwit': 100000.0, 'ETH': 3000.0, 'USDC-ERC20': 1.0};

double? _price(String coin) => _prices[coin];

/// Network fees for a BTC -> USDC taker swap at today's estimate:
/// BTC lock $2, USDC claim paid in ETH $0.90, BTC fee transaction $2.
List<NetworkFeeItem> _btcUsdcFees(double spike) => [
  NetworkFeeItem(coin: 'BTC-segwit', amount: 0.00002 * spike),
  NetworkFeeItem(coin: 'ETH', amount: 0.0003 * spike),
  NetworkFeeItem(coin: 'BTC-segwit', amount: 0.00002 * spike),
];

DynamicMinimumResult _btc(double sellBtc, {double spike = 1}) =>
    evaluateDynamicMinimum(
      sellCoin: 'BTC-segwit',
      buyCoin: 'USDC-ERC20',
      sellAmount: sellBtc,
      networkFees: _btcUsdcFees(spike),
      usdPrice: _price,
      exchangeFee: const NetworkFeeItem(coin: 'BTC-segwit', amount: 0.00001),
    );

void testDynamicMinimum() {
  group('Maker offers', () {
    DynamicMinimumResult maker(double sellBtc) => evaluateDynamicMinimum(
      sellCoin: 'BTC-segwit',
      buyCoin: 'USDC-ERC20',
      sellAmount: sellBtc,
      networkFees: _btcUsdcFees(1),
      usdPrice: _price,
    );

    test('an offer below the minimum is refused like a taker trade', () {
      final small = maker(0.0001);
      expect(small.allowsTrade, isFalse);
      expect(small.minimumUsd, greaterThanOrEqualTo(50));
      expect(maker(0.01).allowsTrade, isTrue);
    });

    test('the maker confirmation shows the minimum and locks Confirm', () {
      final source = File(
        'lib/views/dex/simple/confirm/maker_order_confirmation.dart',
      ).readAsStringSync();
      expect(source, contains('evaluateTradePreimage(preimage'));
      expect(source, contains('TakerDynamicMinimumNotice(result: minimum)'));
      expect(source, contains('!minimumAllowsTrade'));
    });
  });

  test('pair names and tickers', () {
    expect(baseTicker('BTC-segwit'), 'BTC');
    expect(baseTicker('USDC-ERC20'), 'USDC');
    expect(pairKey('USDC-ERC20', 'BTC-segwit'), 'BTC/USDC');
    expect(pairKey('ETH', 'USDC-ERC20'), 'ETH/USDC');
    expect(DynamicMinimumConfig.standard.floorUsdFor('ETH', 'USDC-ERC20'), 10);
    expect(
      DynamicMinimumConfig.standard.floorUsdFor('USDC-ERC20', 'BTC-segwit'),
      50,
    );
  });

  test(
    'normal fees: minimum follows the fee rule and a \$1000 trade passes',
    () {
      final r = _btc(0.01);
      expect(r.status, DynamicMinimumStatus.ok);
      expect(r.allowsTrade, isTrue);
      expect(r.networkFeesUsd, closeTo(4.9, 1e-9));
      expect(r.networkFeesUpToUsd, closeTo(9.8, 1e-9));
      expect(r.minByFeeUsd, closeTo(490, 1e-6));
      expect(r.minimumUsd, closeTo(490, 1e-6));
      // Up to: network fees with buffer plus the $1 exchange fee.
      expect(r.totalCostUpToUsd, closeTo(10.8, 1e-9));
    },
  );

  test('2x fee spike: minimum doubles and a \$1000 trade still passes', () {
    final r = _btc(0.01, spike: 2);
    expect(r.minimumUsd, closeTo(980, 1e-6));
    expect(r.status, DynamicMinimumStatus.ok);
  });

  test('10x fee spike: a \$1000 trade is blocked with fee_too_high', () {
    final r = _btc(0.01, spike: 10);
    expect(r.minimumUsd, closeTo(4900, 1e-6));
    expect(r.status, DynamicMinimumStatus.feeTooHigh);
    expect(r.status.code, 'fee_too_high');
    expect(r.allowsTrade, isFalse);
  });

  test('small trade below the fee rule is fee_too_high', () {
    expect(_btc(0.001).status, DynamicMinimumStatus.feeTooHigh);
  });

  test('ETH/USDC: the \$10 floor applies when fees are low', () {
    double? price(String c) => _prices[c];
    DynamicMinimumResult eth(double amount) => evaluateDynamicMinimum(
      sellCoin: 'ETH',
      buyCoin: 'USDC-ERC20',
      sellAmount: amount,
      networkFees: const [NetworkFeeItem(coin: 'ETH', amount: 0.00001)],
      usdPrice: price,
    );
    final low = eth(0.002); // $6
    expect(low.minimumUsd, 10);
    expect(low.status, DynamicMinimumStatus.belowDynamicMinimum);
    expect(low.status.code, 'below_dynamic_minimum');
    expect(eth(0.004).status, DynamicMinimumStatus.ok); // $12
  });

  test('the engine minimum wins when it is the largest', () {
    final r = evaluateDynamicMinimum(
      sellCoin: 'BTC-segwit',
      buyCoin: 'USDC-ERC20',
      sellAmount: 0.00005,
      networkFees: const [],
      usdPrice: (_) => 1000000,
    );
    expect(r.engineMinUsd, closeTo(54.6, 1e-6));
    expect(r.minimumUsd, closeTo(54.6, 1e-6));
    expect(r.status, DynamicMinimumStatus.belowDynamicMinimum);
  });

  test('missing price blocks the trade with price_unavailable', () {
    final noSellPrice = evaluateDynamicMinimum(
      sellCoin: 'BTC-segwit',
      buyCoin: 'USDC-ERC20',
      sellAmount: 1,
      networkFees: const [],
      usdPrice: (_) => null,
    );
    expect(noSellPrice.status, DynamicMinimumStatus.priceUnavailable);
    expect(noSellPrice.allowsTrade, isFalse);

    final noFeePrice = evaluateDynamicMinimum(
      sellCoin: 'BTC-segwit',
      buyCoin: 'USDC-ERC20',
      sellAmount: 1,
      networkFees: const [NetworkFeeItem(coin: 'XYZ', amount: 1)],
      usdPrice: (c) => c == 'XYZ' ? null : 100000,
    );
    expect(noFeePrice.status.code, 'price_unavailable');
  });
}
