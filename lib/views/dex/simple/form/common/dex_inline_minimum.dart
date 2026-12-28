// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/bloc/taker_form/taker_bloc.dart';
import 'package:web_dex/bloc/taker_form/taker_state.dart';
import 'package:web_dex/blocs/maker_form_bloc.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/dynamic_minimum.dart';
import 'package:web_dex/model/trade_preimage.dart';
import 'package:web_dex/views/dex/simple/confirm/taker_dynamic_minimum.dart';

/// The trade minimum shown in the swap form while the user types, for both
/// taking and posting an offer, so a trade that is too small is clear before
/// the confirmation screen. It uses the same rule as the confirmation:
/// network fees from the latest engine quote when there is one for these
/// coins, otherwise the pair's floor and the engine's own minimum.
class DexInlineMinimum extends StatelessWidget {
  const DexInlineMinimum({
    super.key,
    required this.sellCoin,
    required this.buyCoin,
    required this.sellAmount,
    required this.usdPrice,
    this.preimage,
  });

  final String? sellCoin;
  final String? buyCoin;
  final double? sellAmount;
  final double? Function(String coin) usdPrice;
  final TradePreimage? preimage;

  /// The minimum check for these inputs, or null when there is no sell coin.
  static DynamicMinimumResult? evaluate({
    required String? sellCoin,
    required String? buyCoin,
    required double? sellAmount,
    required double? Function(String coin) usdPrice,
    TradePreimage? preimage,
  }) {
    if (sellCoin == null) return null;
    final quote = preimage;
    final quoteFits =
        quote != null &&
        quote.request.base == sellCoin &&
        (buyCoin == null || quote.request.rel == buyCoin);
    return evaluateDynamicMinimum(
      sellCoin: sellCoin,
      buyCoin: buyCoin ?? '',
      sellAmount: sellAmount ?? 0,
      networkFees: quoteFits ? preimageNetworkFees(quote) : const [],
      usdPrice: usdPrice,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    // The floor depends on the pair ($50 for BTC/USDC, $10 for ETH/USDC), so
    // no minimum shows until both coins are chosen.
    if (buyCoin == null || buyCoin!.isEmpty) return const SizedBox.shrink();
    final result = evaluate(
      sellCoin: sellCoin,
      buyCoin: buyCoin,
      sellAmount: sellAmount,
      usdPrice: usdPrice,
      preimage: preimage,
    );
    final minimum = result?.minimumUsd;
    if (result == null || minimum == null) return const SizedBox.shrink();

    final typed = (sellAmount ?? 0) > 0;
    final below = typed && !result.allowsTrade;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: below ? FontWeight.w600 : FontWeight.w500,
      color: below
          ? theme.colorScheme.error
          : theme.textTheme.bodyMedium?.color,
    );
    final text = below
        ? LocaleKeys.dynMinInlineBelow.tr(
            args: [formatUsd(minimum), formatUsd(result.tradeUsd ?? 0)],
          )
        : LocaleKeys.dynMinInlineMinimum.tr(args: [formatUsd(minimum)]);
    return Padding(
      key: Key(below ? 'inline-minimum-below' : 'inline-minimum'),
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            below ? Icons.error_outline : Icons.info_outline,
            size: 16,
            color: style?.color,
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

/// The app's USD price for [coin], or null when unknown.
double? _usdPrice(CoinsRepo repo, String coin) =>
    repo.getCoin(coin)?.usdPrice?.price?.toDouble();

/// [DexInlineMinimum] for the offer (maker) form.
class MakerInlineMinimum extends StatelessWidget {
  const MakerInlineMinimum({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = RepositoryProvider.of<MakerFormBloc>(context);
    final repo = RepositoryProvider.of<CoinsRepo>(context);
    return StreamBuilder<Coin?>(
      initialData: bloc.sellCoin,
      stream: bloc.outSellCoin,
      builder: (context, sell) => StreamBuilder<Coin?>(
        initialData: bloc.buyCoin,
        stream: bloc.outBuyCoin,
        builder: (context, buy) => StreamBuilder<Rational?>(
          initialData: bloc.sellAmount,
          stream: bloc.outSellAmount,
          builder: (context, amount) => StreamBuilder<TradePreimage?>(
            initialData: bloc.preimage,
            stream: bloc.outPreimage,
            builder: (context, quote) => DexInlineMinimum(
              sellCoin: sell.data?.abbr,
              buyCoin: buy.data?.abbr,
              sellAmount: amount.data?.toDouble(),
              preimage: quote.data,
              usdPrice: (coin) => _usdPrice(repo, coin),
            ),
          ),
        ),
      ),
    );
  }
}

/// [DexInlineMinimum] for the take-an-offer (taker) form.
class TakerInlineMinimum extends StatelessWidget {
  const TakerInlineMinimum({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = RepositoryProvider.of<CoinsRepo>(context);
    return BlocBuilder<TakerBloc, TakerState>(
      builder: (context, state) => DexInlineMinimum(
        sellCoin: state.sellCoin?.abbr,
        buyCoin: state.selectedOrder?.coin,
        sellAmount: state.sellAmount?.toDouble(),
        preimage: state.tradePreimage,
        usdPrice: (coin) => _usdPrice(repo, coin),
      ),
    );
  }
}
