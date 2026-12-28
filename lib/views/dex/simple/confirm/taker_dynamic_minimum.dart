// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/dynamic_minimum.dart';
import 'package:web_dex/model/trade_preimage.dart';
import 'package:web_dex/model/trade_preimage_extended_fee_info.dart';

/// Runs the dynamic minimum check on a quote from the swap engine, for a
/// taker trade or a maker offer alike. A maker quote has no exchange fee.
DynamicMinimumResult evaluateTradePreimage(
  TradePreimage preimage,
  CoinsRepo coinsRepo,
) {
  return evaluateDynamicMinimum(
    sellCoin: preimage.request.base,
    buyCoin: preimage.request.rel,
    sellAmount: preimage.request.volume?.toDouble() ?? 0,
    networkFees: preimageNetworkFees(preimage),
    exchangeFee: preimage.takerFee == null
        ? null
        : _feeItem(preimage.takerFee!),
    usdPrice: (coin) => coinsRepo.getCoin(coin)?.usdPrice?.price?.toDouble(),
  );
}

/// A quote fee as a [NetworkFeeItem] in whole coins.
NetworkFeeItem _feeItem(TradePreimageExtendedFeeInfo fee) =>
    NetworkFeeItem(coin: fee.coin, amount: fee.amountRational.toDouble());

/// Every network fee in a swap engine quote: sending, receiving and the
/// transaction that pays the exchange fee.
List<NetworkFeeItem> preimageNetworkFees(TradePreimage preimage) => [
  _feeItem(preimage.baseCoinFee),
  _feeItem(preimage.relCoinFee),
  if (preimage.feeToSendTakerFee != null) _feeItem(preimage.feeToSendTakerFee!),
];

/// A dollar amount with two decimals, such as "$12.50".
String formatUsd(double value) => '\$${value.toStringAsFixed(2)}';

/// Message shown above the confirm button when the trade is below the
/// dynamic minimum. Shows nothing when the trade may go ahead.
class TakerDynamicMinimumNotice extends StatelessWidget {
  const TakerDynamicMinimumNotice({super.key, required this.result});

  final DynamicMinimumResult result;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    if (result.allowsTrade) return const SizedBox.shrink();

    final String message;
    switch (result.status) {
      case DynamicMinimumStatus.feeTooHigh:
        message = LocaleKeys.dynMinFeeTooHigh.tr(
          args: [
            formatUsd(result.networkFeesUpToUsd!),
            formatUsd(result.minimumUsd!),
            formatUsd(result.tradeUsd!),
          ],
        );
      case DynamicMinimumStatus.belowDynamicMinimum:
        message = LocaleKeys.dynMinBelowMinimum.tr(
          args: [formatUsd(result.minimumUsd!), formatUsd(result.tradeUsd!)],
        );
      case DynamicMinimumStatus.priceUnavailable:
        message = LocaleKeys.dynMinPriceUnavailable.tr();
      case DynamicMinimumStatus.ok:
        return const SizedBox.shrink();
    }

    final Color color = Theme.of(context).colorScheme.error;
    return Container(
      key: Key('dynamic-minimum-${result.status.code}'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        '$message (${result.status.code})',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
      ),
    );
  }
}
