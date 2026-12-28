// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/painting.dart';

/// The one place that sets the colors for a price that went up or down.
///
/// The same pair is used in light and dark mode, on every screen: price
/// change percentages, the coin sparkline, profit and loss, incoming and
/// outgoing amounts, DEX price comparisons and the order book (bids and asks).
/// The values are the green and red that CoinMarketCap uses, which sit well
/// next to the AuTrade gold on both white and black backgrounds.
///
/// Error and warning colors are separate (`warningColor`, `error`) and are
/// not changed by this pair.
abstract final class PriceTrendColors {
  /// A price, balance or amount that went up (bids in the order book).
  static const Color up = Color(0xFF16C784);

  /// A price, balance or amount that went down (asks in the order book).
  static const Color down = Color(0xFFEA3943);
}
