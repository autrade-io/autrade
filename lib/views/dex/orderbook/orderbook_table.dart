import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/model/orderbook/order.dart';
import 'package:web_dex/model/orderbook/orderbook.dart';
import 'package:web_dex/shared/utils/formatters.dart';
import 'package:web_dex/views/dex/market_strip/market_strip_data.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_table_item.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_table_title.dart';

class OrderbookTable extends StatelessWidget {
  const OrderbookTable(
    this.orderbook, {
    Key? key,
    this.myOrder,
    this.selectedOrderUuid,
    this.onAskClick,
    this.onBidClick,
  }) : super(key: key);

  final Orderbook orderbook;
  final Order? myOrder;
  final String? selectedOrderUuid;
  final Function(Order)? onAskClick;
  final Function(Order)? onBidClick;

  @override
  Widget build(BuildContext context) {
    final highestVolume = _getHighestVolume();

    return Container(
      key: const Key('orderbook-asks-bids-container'),
      constraints: const BoxConstraints(maxHeight: 375),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            Flexible(child: _buildAsks(highestVolume)),
            SizedBox(
              height: 30,
              child: Row(
                children: [
                  // AuTrade: the spread between the best offers, beside the price.
                  Expanded(child: _buildSpotPrice(context)),
                  _buildSpread(),
                ],
              ),
            ),
            Flexible(child: _buildBids(highestVolume)),
          ],
        ),
      ),
    );
  }

  Widget _buildSpotPrice(BuildContext context) {
    const TextStyle style = TextStyle(fontSize: 11);
    final coinsRepository = RepositoryProvider.of<CoinsRepo>(context);
    final Coin? baseCoin = coinsRepository.getCoin(orderbook.base);
    final Coin? relCoin = coinsRepository.getCoin(orderbook.rel);
    if (baseCoin == null || relCoin == null) return const SizedBox.shrink();

    final double? baseUsdPrice = baseCoin.usdPrice?.price?.toDouble();
    final double? relUsdPrice = relCoin.usdPrice?.price?.toDouble();
    if (baseUsdPrice == null || relUsdPrice == null) {
      return const SizedBox.shrink();
    }
    if (baseUsdPrice == 0 || relUsdPrice == 0) {
      return const SizedBox.shrink();
    }

    final double spotPrice = baseUsdPrice / relUsdPrice;

    return Row(
      children: [
        const SizedBox(width: 10),
        Text(
          formatAmt(spotPrice),
          style: style.copyWith(fontWeight: FontWeight.w500),
        ),
        const Text(' ≈ ', style: style),
        Text('\$$baseUsdPrice', style: style),
      ],
    );
  }

  /// The gap between the best sell and the best buy offer, in percent.
  Widget _buildSpread() {
    final spread = spreadPercent(
      bestAsk(orderbook.asks),
      bestBid(orderbook.bids),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: Text(
        '${LocaleKeys.auiOrderBookSpread.tr()} '
        '${spread == null ? orderbookNoValue : '${spread.toStringAsFixed(2)}%'}',
        key: const Key('orderbook-spread'),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: dexPageColors.inactiveText,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 0),
      child: Column(
        children: [
          Row(
            // AuTrade: three columns: price, amount and running total.
            key: const Key('orderbook-header'),
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OrderbookTableTitle(
                    LocaleKeys.price.tr(),
                    suffix: Coin.normalizeAbbr(orderbook.rel),
                  ),
                ),
              ),
              SizedBox(
                width: orderbookAmountColumnWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OrderbookTableTitle(
                      LocaleKeys.auiOrderBookAmount.tr(),
                      suffix: Coin.normalizeAbbr(orderbook.base),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: orderbookTotalColumnWidth,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: OrderbookTableTitle(
                      LocaleKeys.auiOrderBookTotal.tr(),
                      suffix: Coin.normalizeAbbr(orderbook.base),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          const UiDivider(),
          const SizedBox(height: 0),
        ],
      ),
    );
  }

  Widget _buildAsks(Rational highestVolume) {
    final List<Order> asks = List.from(orderbook.asks);
    if (myOrder?.direction == OrderDirection.ask) {
      asks.add(myOrder!);
    }

    asks.sort((a, b) {
      if (a.price > b.price) return 1;
      if (a.price < b.price) return -1;

      if (a.maxVolume > b.maxVolume) return -1;
      if (a.maxVolume < b.maxVolume) return 1;

      return 0;
    });

    if (asks.isEmpty) {
      return Row(
        children: [
          const SizedBox(width: 4),
          Text(
            LocaleKeys.orderBookNoAsks.tr(),
            style: TextStyle(fontSize: 11, color: theme.custom.asksColor),
          ),
        ],
      );
    }
    final askTotals = _runningTotals(asks);
    final scrollController = ScrollController();
    return DexScrollbar(
      isMobile: isMobile,
      scrollController: scrollController,
      child: ListView.builder(
        key: const Key('orderbook-asks-list'),
        controller: scrollController,
        reverse: true,
        primary: false,
        shrinkWrap: true,
        itemCount: asks.length,
        itemBuilder: (context, i) {
          final Order ask = asks[i];
          late double volFraction;
          try {
            volFraction = (ask.maxVolume / highestVolume).toDouble();
          } catch (_) {
            volFraction = 1;
          }

          return OrderbookTableItem(
            ask,
            key: Key('orderbook-ask-item-${ask.uuid ?? 'target'}'),
            volumeFraction: volFraction,
            total: askTotals[i],
            onClick: onAskClick,
            isSelected: ask.uuid == selectedOrderUuid,
          );
        },
      ),
    );
  }

  Widget _buildBids(Rational highestVolume) {
    final List<Order> bids = List.from(orderbook.bids);
    if (myOrder?.direction == OrderDirection.bid) {
      bids.add(myOrder!);
    }

    bids.sort((a, b) {
      if (a.price > b.price) return -1;
      if (a.price < b.price) return 1;

      if (a.maxVolume > b.maxVolume) return -1;
      if (a.maxVolume < b.maxVolume) return 1;

      return 0;
    });

    if (bids.isEmpty) {
      return Row(
        children: [
          const SizedBox(width: 4),
          Text(
            LocaleKeys.orderBookNoBids.tr(),
            style: TextStyle(fontSize: 11, color: theme.custom.bidsColor),
          ),
        ],
      );
    }
    final bidTotals = _runningTotals(bids);
    final scrollController = ScrollController();
    return DexScrollbar(
      isMobile: isMobile,
      scrollController: scrollController,
      child: ListView.builder(
        key: const Key('orderbook-bids-list'),
        controller: scrollController,
        primary: false,
        shrinkWrap: true,
        itemCount: bids.length,
        itemBuilder: (context, i) {
          final Order bid = bids[i];
          late double volFraction;
          try {
            volFraction = (bid.maxVolume / highestVolume).toDouble();
          } catch (_) {
            volFraction = 1;
          }

          return OrderbookTableItem(
            bid,
            key: Key('orderbook-bid-item-${bid.uuid}'),
            volumeFraction: volFraction,
            total: bidTotals[i],
            onClick: onBidClick,
            isSelected: bid.uuid == selectedOrderUuid,
          );
        },
      ),
    );
  }

  /// Running totals for [fromBest] (sorted from the best price outward).
  /// Your own order preview is not part of the book, so it adds nothing and
  /// shows no total.
  List<Rational?> _runningTotals(List<Order> fromBest) {
    final real = [
      for (final o in fromBest)
        if (o.uuid != orderPreviewUuid) o,
    ];
    final sums = cumulativeVolumes(real);
    var k = 0;
    return [
      for (final o in fromBest) o.uuid == orderPreviewUuid ? null : sums[k++],
    ];
  }

  Rational _getHighestVolume() {
    final List<Order> allOrders = [...orderbook.asks, ...orderbook.bids];
    Rational highest = Rational.zero;

    for (Order order in allOrders) {
      if (order.maxVolume > highest) highest = order.maxVolume;
    }

    return highest;
  }
}

/// Width of the amount and total columns of the order book.
const double orderbookAmountColumnWidth = 84;
const double orderbookTotalColumnWidth = 84;

/// Shown in place of a value that is not known.
const String orderbookNoValue = '--';
