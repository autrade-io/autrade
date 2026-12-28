// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:rational/rational.dart';
import 'package:web_dex/model/orderbook/order.dart';
import 'package:web_dex/model/orderbook/orderbook.dart';

/// The four numbers on the market strip above the swap form, for one pair
/// (base priced in rel). A value is null when it is not known: no pair
/// chosen, no market price, or no offer on that side of the order book.
class MarketStripData {
  const MarketStripData({
    this.marketPrice,
    this.change24h,
    this.bestBuy,
    this.bestSell,
  });

  /// Market price of one base coin in rel coins, from the price feed.
  final double? marketPrice;

  /// 24 hour change of [marketPrice], in percent.
  final double? change24h;

  /// Highest price someone in our order book pays for the base coin.
  final Rational? bestBuy;

  /// Lowest price someone in our order book sells the base coin for.
  final Rational? bestSell;

  /// A strip with no values yet.
  static const empty = MarketStripData();

  /// Builds the strip from the USD prices and 24 hour changes (in percent)
  /// of the two coins and the order book of the pair.
  static MarketStripData compute({
    double? baseUsd,
    double? relUsd,
    double? baseChange24h,
    double? relChange24h,
    Orderbook? orderbook,
  }) {
    return MarketStripData(
      marketPrice: pairPrice(baseUsd, relUsd),
      change24h: pairChangePercent(baseChange24h, relChange24h),
      bestBuy: orderbook == null ? null : bestBid(orderbook.bids),
      bestSell: orderbook == null ? null : bestAsk(orderbook.asks),
    );
  }
}

/// Price of one base coin in rel coins, or null without both USD prices.
double? pairPrice(double? baseUsd, double? relUsd) {
  if (baseUsd == null || relUsd == null) return null;
  if (baseUsd <= 0 || relUsd <= 0) return null;
  return baseUsd / relUsd;
}

/// 24 hour change of the pair price, in percent, from the 24 hour changes of
/// the two coins against the dollar (also in percent).
double? pairChangePercent(double? baseChange, double? relChange) {
  if (baseChange == null || relChange == null) return null;
  final relFactor = 1 + relChange / 100;
  if (relFactor <= 0) return null;
  return ((1 + baseChange / 100) / relFactor - 1) * 100;
}

/// Highest bid price, or null when nobody is buying.
Rational? bestBid(List<Order> bids) {
  Rational? best;
  for (final o in bids) {
    if (best == null || o.price > best) best = o.price;
  }
  return best;
}

/// Lowest ask price, or null when nobody is selling.
Rational? bestAsk(List<Order> asks) {
  Rational? best;
  for (final o in asks) {
    if (best == null || o.price < best) best = o.price;
  }
  return best;
}

/// Gap between the best ask and the best bid, in percent of their middle.
/// Null when a side is empty or a price is not above zero.
double? spreadPercent(Rational? ask, Rational? bid) {
  if (ask == null || bid == null) return null;
  if (ask <= Rational.zero || bid <= Rational.zero) return null;
  final mid = (ask + bid) / Rational.fromInt(2);
  return ((ask - bid) / mid).toDouble() * 100;
}

/// Running total of the amounts of [ordersFromBest], which start at the best
/// price: entry i is how much can be traded down to order i.
List<Rational> cumulativeVolumes(List<Order> ordersFromBest) {
  var sum = Rational.zero;
  return [for (final o in ordersFromBest) sum += o.maxVolume];
}
