// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

import 'package:http/http.dart' as http;

/// The parts of `web/fees/fees.json` that the in-app Fees screen shows.
///
/// The app reads the same file that agents read, so there is one source
/// for the fee rules.
class FeeSchedule {
  const FeeSchedule({
    required this.live,
    required this.takerFeeBps,
    required this.makerFeeBps,
    required this.discountFeeBps,
    required this.discountLive,
    required this.feeFloorPerCoin,
    required this.engineMinVolumePerCoin,
    required this.minTradeUsdByPair,
    required this.bufferMultiplier,
    required this.maxNetworkFeeShare,
    required this.feeAddressSet,
    this.feeAddressBtc,
    this.feeAddressEth,
  });

  /// Reads the schedule from the decoded fees.json object.
  ///
  /// Missing optional sections give empty maps, null or false. Throws a
  /// [TypeError] when `taker_fee_bps`, `maker_fee_bps` or `discount_fee_bps`
  /// is missing or not a number.
  factory FeeSchedule.fromJson(Map<String, dynamic> json) {
    // Coin -> decimal string map; skips the "rule" text and non-string values.
    Map<String, String> coinAmounts(Object? value) {
      if (value is! Map) return const {};
      return {
        for (final entry in value.entries)
          if (entry.key != 'rule' && entry.value is String)
            entry.key as String: entry.value as String,
      };
    }

    // Pair -> dollar floor map; skips non-number values.
    Map<String, double> pairFloors(Object? value) {
      if (value is! Map) return const {};
      return {
        for (final entry in value.entries)
          if (entry.value is num)
            entry.key as String: (entry.value as num).toDouble(),
      };
    }

    final discount = json['discount'];
    final dynamicMinimum = json['dynamic_minimum'];
    final feeAddress = json['fee_address'];

    return FeeSchedule(
      live: json['live'] == true,
      takerFeeBps: (json['taker_fee_bps'] as num).toInt(),
      makerFeeBps: (json['maker_fee_bps'] as num).toInt(),
      discountFeeBps: (json['discount_fee_bps'] as num).toInt(),
      discountLive: discount is Map && discount['live'] == true,
      feeFloorPerCoin: coinAmounts(json['fee_floor_per_coin']),
      engineMinVolumePerCoin: coinAmounts(json['engine_min_volume_per_coin']),
      minTradeUsdByPair: pairFloors(json['min_trade_usd']),
      bufferMultiplier: dynamicMinimum is Map
          ? (dynamicMinimum['buffer_multiplier'] as num?)?.toDouble()
          : null,
      maxNetworkFeeShare: dynamicMinimum is Map
          ? (dynamicMinimum['max_network_fee_share'] as num?)?.toDouble()
          : null,
      feeAddressSet: feeAddress is Map && feeAddress['set'] == true,
      feeAddressBtc: feeAddress is Map && feeAddress['btc'] is String
          ? feeAddress['btc'] as String
          : null,
      feeAddressEth: feeAddress is Map && feeAddress['eth_and_usdc'] is String
          ? feeAddress['eth_and_usdc'] as String
          : null,
    );
  }

  final bool live;
  final int takerFeeBps;
  final int makerFeeBps;
  final int discountFeeBps;
  final bool discountLive;

  /// Coin abbreviation to the lowest exchange fee, as a decimal string.
  final Map<String, String> feeFloorPerCoin;

  /// Coin abbreviation to the engine's smallest order, as a decimal string.
  final Map<String, String> engineMinVolumePerCoin;

  /// Pair such as `BTC/USDC` to its default dollar floor.
  final Map<String, double> minTradeUsdByPair;
  final double? bufferMultiplier;
  final double? maxNetworkFeeShare;
  final bool feeAddressSet;

  /// The BTC address the exchange fee goes to, when published.
  final String? feeAddressBtc;

  /// The Ethereum address the exchange fee goes to (ETH and USDC), when
  /// published.
  final String? feeAddressEth;
}

/// Basis points as a percentage: 10 -> `0.10%`, 0 -> `0%`.
String bpsToPercent(int bps) =>
    bps == 0 ? '0%' : '${(bps / 100).toStringAsFixed(2)}%';

/// A share as a percentage: 0.02 -> `2%`.
String shareToPercent(double share) {
  final percent = share * 100;
  return percent == percent.roundToDouble()
      ? '${percent.round()}%'
      : '${percent.toStringAsFixed(2)}%';
}

/// Fetches the text at [uri]; replaceable in tests.
typedef FeeScheduleFetcher = Future<String> Function(Uri uri);

/// Default fetcher: HTTP GET of [uri]. Throws an [Exception] for any status
/// other than 200.
Future<String> _httpFetch(Uri uri) async {
  final response = await http.get(uri);
  if (response.statusCode != 200) {
    throw Exception('fees.json returned ${response.statusCode}');
  }
  return response.body;
}

/// Loads fees.json from the same site the app is served from.
///
/// [uri] defaults to `/fees/fees.json` on the current origin; [fetch]
/// defaults to an HTTP GET. Throws when the fetch fails or the file is not
/// valid fees.json.
Future<FeeSchedule> loadFeeSchedule({
  FeeScheduleFetcher fetch = _httpFetch,
  Uri? uri,
}) async {
  final body = await fetch(uri ?? Uri.base.resolve('/fees/fees.json'));
  return FeeSchedule.fromJson(jsonDecode(body) as Map<String, dynamic>);
}
