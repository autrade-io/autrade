// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/dynamic_minimum.dart';
import 'package:web_dex/model/trade_preimage.dart';
import 'package:web_dex/model/trade_preimage_extended_fee_info.dart';
import 'package:web_dex/shared/utils/formatters.dart';
import 'package:web_dex/views/dex/dex_helpers.dart';
import 'package:web_dex/views/dex/simple/confirm/taker_dynamic_minimum.dart';
import 'package:web_dex/views/dex/simple/form/taker/taker_fee_tiers.dart';

/// Shows the full estimated cost of a taker swap before it is confirmed:
/// the exchange fee (with the rate the swap engine actually applies), every
/// network fee, the total, the expected swap time, and the fact that fees
/// already paid are not refunded if the swap fails partway.
class TakerCostBreakdown extends StatelessWidget {
  const TakerCostBreakdown({
    super.key,
    required this.preimage,
    required this.sellAmount,
    this.minimum,
  });

  final TradePreimage preimage;
  final Rational? sellAmount;

  /// Result of the dynamic minimum check, if it could be run.
  final DynamicMinimumResult? minimum;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final coinsRepository = RepositoryProvider.of<CoinsRepo>(context);
    final labelStyle = theme.custom.tradingFormDetailsLabel;
    final valueStyle = theme.custom.tradingFormDetailsContent;
    final smallStyle = Theme.of(context).textTheme.bodySmall;

    final exchangeFee = preimage.takerFee;
    final networkFees = <(TradePreimageExtendedFeeInfo, String)>[
      (
        preimage.baseCoinFee,
        LocaleKeys.swapFeeDetailsSendCoinTxFee.tr(
          args: [preimage.baseCoinFee.coin],
        ),
      ),
      (
        preimage.relCoinFee,
        LocaleKeys.swapFeeDetailsReceiveCoinTxFee.tr(
          args: [preimage.relCoinFee.coin],
        ),
      ),
      if (preimage.feeToSendTakerFee != null)
        (
          preimage.feeToSendTakerFee!,
          LocaleKeys.swapFeeDetailsSendTradingFeeTxFee.tr(),
        ),
    ].where((e) => e.$1.amountRational > Rational.zero).toList();

    return Container(
      key: const Key('taker-cost-breakdown'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            LocaleKeys.costBreakdownTitle.tr(),
            style: labelStyle.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (exchangeFee != null)
            _row(
              context,
              _exchangeFeeLabel(exchangeFee),
              _amount(context, exchangeFee),
              labelStyle,
              valueStyle,
            ),
          const SizedBox(height: 6),
          Text(LocaleKeys.costBreakdownNetworkFees.tr(), style: labelStyle),
          for (final (fee, label) in networkFees)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, top: 2),
              child: _row(
                context,
                label,
                _amount(context, fee),
                smallStyle,
                smallStyle,
              ),
            ),
          const Divider(height: 16),
          _row(
            context,
            LocaleKeys.totalFees.tr(),
            getTotalFee(preimage.totalFees, coinsRepository.getCoin),
            labelStyle.copyWith(fontWeight: FontWeight.w700),
            valueStyle.copyWith(fontWeight: FontWeight.w700),
          ),
          if (minimum?.totalCostUpToUsd != null) ...[
            const SizedBox(height: 4),
            _row(
              context,
              LocaleKeys.dynMinTotalUpTo.tr(),
              formatUsd(minimum!.totalCostUpToUsd!),
              labelStyle.copyWith(fontWeight: FontWeight.w700),
              valueStyle.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(LocaleKeys.dynMinUpToNote.tr(), style: smallStyle),
          ],
          if (minimum?.minimumUsd != null) ...[
            const SizedBox(height: 6),
            _row(
              context,
              LocaleKeys.dynMinMinimumNow.tr(),
              formatUsd(minimum!.minimumUsd!),
              labelStyle,
              valueStyle,
            ),
          ],
          const SizedBox(height: 10),
          const TakerFeeTiers(),
        ],
      ),
    );
  }

  /// Label for the exchange fee row, with the rate (such as "0.1%") when the
  /// fee is paid in the coin sold and the amount sold is known.
  String _exchangeFeeLabel(TradePreimageExtendedFeeInfo fee) {
    final volume = sellAmount;
    if (volume == null ||
        volume <= Rational.zero ||
        fee.coin != preimage.request.base) {
      return LocaleKeys.costBreakdownExchangeFee.tr();
    }
    final percent = (fee.amountRational / volume).toDouble() * 100;
    final rate = cutTrailingZeros(percent.toStringAsFixed(3));
    return LocaleKeys.costBreakdownExchangeFeeRate.tr(args: ['$rate%']);
  }

  /// A fee as "amount COIN (fiat value)".
  String _amount(BuildContext context, TradePreimageExtendedFeeInfo fee) {
    final amount = cutTrailingZeros(
      formatAmt(double.tryParse(fee.amount) ?? 0),
    );
    final fiat = getFormattedFiatAmount(
      context,
      fee.coin,
      fee.amountRational,
      8,
    );
    return '$amount ${fee.coin} ($fiat)';
  }

  /// One label and value row of the breakdown.
  Widget _row(
    BuildContext context,
    String label,
    String value,
    TextStyle? labelStyle,
    TextStyle? valueStyle,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: labelStyle)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(value, style: valueStyle, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}
