// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
/// Dynamic minimum trade size for AuTrade taker swaps.
///
/// The exchange fee is paid up front and is not refunded if a swap fails,
/// and network fees can rise while a swap runs. A fixed dollar floor is not
/// enough, so the minimum is the largest of:
///
/// * the swap engine's own technical minimum for the coin being sent,
/// * the default dollar floor for the pair ($50 BTC/USDC, $10 ETH/USDC),
/// * the size at which the estimated network fees, multiplied by a safety
///   buffer, stay within 2% of the trade value:
///   `minByFeeUsd = networkFeesUsd * bufferMultiplier / maxNetworkFeeShare`.
///
/// Keep the numbers in sync with `web/fees/fees.json` and `web/llms.txt`.
library;

/// Error codes, also used in fees.json and llms.txt.
enum DynamicMinimumStatus {
  /// The trade is at or above the dynamic minimum.
  ok('ok'),

  /// Below the minimum because network fees would exceed 2% of the trade.
  feeTooHigh('fee_too_high'),

  /// Below the dollar floor or the engine minimum.
  belowDynamicMinimum('below_dynamic_minimum'),

  /// A USD price or a fee estimate is missing, so the minimum cannot be
  /// checked. The trade is blocked to stay on the safe side.
  priceUnavailable('price_unavailable');

  const DynamicMinimumStatus(this.code);

  final String code;
}

/// The numbers behind the dynamic minimum. [standard] holds AuTrade's values.
class DynamicMinimumConfig {
  const DynamicMinimumConfig({
    this.bufferMultiplier = 2.0,
    this.maxNetworkFeeShare = 0.02,
    this.floorUsdByPair = const {'BTC/USDC': 50, 'ETH/USDC': 10},
    this.defaultFloorUsd = 50,
    this.engineMinVolumeByTicker = const {
      'BTC': 0.0000546,
      'ETH': 0.000000000000000001,
      'USDC': 0.000001,
    },
  });

  /// Multiplier on the current network-fee estimate, to absorb fee rises
  /// before the swap ends.
  final double bufferMultiplier;

  /// Largest share of the trade value that network fees may take.
  final double maxNetworkFeeShare;

  final Map<String, double> floorUsdByPair;

  /// Floor for a pair that is not listed.
  final double defaultFloorUsd;

  /// The engine's minimum order volume per coin, in whole coins.
  final Map<String, double> engineMinVolumeByTicker;

  /// The rules AuTrade uses.
  static const DynamicMinimumConfig standard = DynamicMinimumConfig();

  /// The dollar floor for the pair of [sellTicker] and [buyTicker], or
  /// [defaultFloorUsd] when the pair is not listed.
  double floorUsdFor(String sellTicker, String buyTicker) {
    final pair = pairKey(sellTicker, buyTicker);
    return floorUsdByPair[pair] ?? defaultFloorUsd;
  }
}

/// Ticker without the network suffix: `BTC-segwit` -> `BTC`,
/// `USDC-ERC20` -> `USDC`.
String baseTicker(String abbr) => abbr.split('-').first.toUpperCase();

/// Pair name with USDC as the quote coin, as in fees.json: `BTC/USDC`.
String pairKey(String coinA, String coinB) {
  final a = baseTicker(coinA);
  final b = baseTicker(coinB);
  if (a == 'USDC') return '$b/USDC';
  if (b == 'USDC') return '$a/USDC';
  final sorted = [a, b]..sort();
  return '${sorted[0]}/${sorted[1]}';
}

/// One network fee from a trade quote: an amount in the coin it is paid in.
class NetworkFeeItem {
  const NetworkFeeItem({required this.coin, required this.amount});

  final String coin;
  final double amount;
}

/// The outcome of [evaluateDynamicMinimum]: the status and the USD figures
/// used. The USD figures are null when a price was missing.
class DynamicMinimumResult {
  const DynamicMinimumResult({
    required this.status,
    required this.tradeUsd,
    required this.minimumUsd,
    required this.networkFeesUsd,
    required this.networkFeesUpToUsd,
    required this.exchangeFeeUsd,
    required this.totalCostUpToUsd,
    required this.floorUsd,
    required this.engineMinUsd,
    required this.minByFeeUsd,
  });

  final DynamicMinimumStatus status;
  final double? tradeUsd;
  final double? minimumUsd;

  /// Network fees at today's estimate.
  final double? networkFeesUsd;

  /// Network fees times the safety buffer: what they may rise to.
  final double? networkFeesUpToUsd;
  final double? exchangeFeeUsd;

  /// Exchange fee plus network fees with the buffer: the "up to" cost.
  final double? totalCostUpToUsd;
  final double floorUsd;
  final double? engineMinUsd;
  final double? minByFeeUsd;

  /// True only when [status] is [DynamicMinimumStatus.ok].
  bool get allowsTrade => status == DynamicMinimumStatus.ok;
}

/// Works out the dynamic minimum for one taker trade.
///
/// [usdPrice] returns the USD price of a coin abbreviation, or null when
/// it is unknown. [networkFees] are every network fee in the quote: sending
/// the coin, receiving the other coin, and the separate transaction that
/// pays the exchange fee.
///
/// [sellAmount] is in whole coins of [sellCoin]. [exchangeFee] is shown in
/// the cost but does not change the minimum. Returns
/// [DynamicMinimumStatus.priceUnavailable] (trade blocked) when the sold
/// coin or any fee coin has no price. Never throws.
DynamicMinimumResult evaluateDynamicMinimum({
  required String sellCoin,
  required String buyCoin,
  required double sellAmount,
  required List<NetworkFeeItem> networkFees,
  required double? Function(String coin) usdPrice,
  NetworkFeeItem? exchangeFee,
  DynamicMinimumConfig config = DynamicMinimumConfig.standard,
}) {
  final floorUsd = config.floorUsdFor(sellCoin, buyCoin);
  final sellPrice = usdPrice(sellCoin);

  double? feesUsd = 0;
  for (final fee in networkFees) {
    if (fee.amount <= 0) continue;
    final price = usdPrice(fee.coin);
    if (price == null) {
      feesUsd = null;
      break;
    }
    feesUsd = feesUsd! + fee.amount * price;
  }

  double? exchangeFeeUsd;
  if (exchangeFee != null) {
    final price = usdPrice(exchangeFee.coin);
    exchangeFeeUsd = price == null ? null : exchangeFee.amount * price;
  }

  if (sellPrice == null || sellPrice <= 0 || feesUsd == null) {
    return DynamicMinimumResult(
      status: DynamicMinimumStatus.priceUnavailable,
      tradeUsd: null,
      minimumUsd: null,
      networkFeesUsd: feesUsd,
      networkFeesUpToUsd: null,
      exchangeFeeUsd: exchangeFeeUsd,
      totalCostUpToUsd: null,
      floorUsd: floorUsd,
      engineMinUsd: null,
      minByFeeUsd: null,
    );
  }

  final tradeUsd = sellAmount * sellPrice;
  final engineMinVolume =
      config.engineMinVolumeByTicker[baseTicker(sellCoin)] ?? 0;
  final engineMinUsd = engineMinVolume * sellPrice;
  final feesUpToUsd = feesUsd * config.bufferMultiplier;
  final minByFeeUsd = feesUpToUsd / config.maxNetworkFeeShare;
  final minimumUsd = [
    engineMinUsd,
    floorUsd,
    minByFeeUsd,
  ].reduce((a, b) => a > b ? a : b);

  final DynamicMinimumStatus status;
  if (tradeUsd >= minimumUsd) {
    status = DynamicMinimumStatus.ok;
  } else if (tradeUsd < minByFeeUsd) {
    status = DynamicMinimumStatus.feeTooHigh;
  } else {
    status = DynamicMinimumStatus.belowDynamicMinimum;
  }

  return DynamicMinimumResult(
    status: status,
    tradeUsd: tradeUsd,
    minimumUsd: minimumUsd,
    networkFeesUsd: feesUsd,
    networkFeesUpToUsd: feesUpToUsd,
    exchangeFeeUsd: exchangeFeeUsd,
    totalCostUpToUsd: feesUpToUsd + (exchangeFeeUsd ?? 0),
    floorUsd: floorUsd,
    engineMinUsd: engineMinUsd,
    minByFeeUsd: minByFeeUsd,
  );
}
