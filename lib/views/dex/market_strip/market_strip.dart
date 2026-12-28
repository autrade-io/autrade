// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/coins_bloc/coins_bloc.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/bloc/taker_form/taker_bloc.dart';
import 'package:web_dex/bloc/taker_form/taker_state.dart';
import 'package:web_dex/blocs/maker_form_bloc.dart';
import 'package:web_dex/blocs/orderbook_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/model/orderbook/orderbook.dart';
import 'package:web_dex/model/orderbook_model.dart';
import 'package:web_dex/shared/ui/gradient_border.dart';
import 'package:web_dex/shared/utils/formatters.dart';
import 'package:web_dex/views/dex/market_strip/market_strip_data.dart';

/// Shown in place of a value that is not known.
const String marketStripNoValue = '--';

/// A thin strip above the swap form with four numbers for the pair: the
/// market price, its 24 hour change, and the best buy and sell offers in our
/// order book. Each shows [marketStripNoValue] while it is not known.
class MarketStrip extends StatefulWidget {
  const MarketStrip({super.key, required this.base, required this.rel});

  final Coin? base;
  final Coin? rel;

  @override
  State<MarketStrip> createState() => _MarketStripState();
}

/// Follows the order book of the pair shown.
class _MarketStripState extends State<MarketStrip> {
  late final OrderbookModel _model;

  @override
  void initState() {
    super.initState();
    _model = OrderbookModel(
      base: widget.base,
      rel: widget.rel,
      orderBookRepository: RepositoryProvider.of<OrderbookBloc>(context),
    );
  }

  @override
  void didUpdateWidget(covariant MarketStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.base != oldWidget.base) _model.base = widget.base;
    if (widget.rel != oldWidget.rel) _model.rel = widget.rel;
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.base;
    final rel = widget.rel;
    return StreamBuilder<OrderbookResult?>(
      initialData: _model.response,
      stream: _model.outResponse,
      builder: (context, snapshot) {
        final response = snapshot.data?.response;
        final Orderbook? book = base == null || rel == null || response == null
            ? null
            : Orderbook.fromSdkResponse(response);
        return BlocBuilder<CoinsBloc, CoinsState>(
          buildWhen: (a, b) => a.prices != b.prices,
          builder: (context, coins) {
            final data = base == null || rel == null
                ? MarketStripData.empty
                : MarketStripData.compute(
                    baseUsd: coins.getPriceForAsset(base.id)?.price?.toDouble(),
                    relUsd: coins.getPriceForAsset(rel.id)?.price?.toDouble(),
                    baseChange24h: coins.get24hChangeForAsset(base.id),
                    relChange24h: coins.get24hChangeForAsset(rel.id),
                    orderbook: book,
                  );
            return MarketStripView(
              data: data,
              relAbbr: rel == null ? null : Coin.normalizeAbbr(rel.abbr),
            );
          },
        );
      },
    );
  }
}

/// The strip itself, drawn from [data]; prices are in [relAbbr].
class MarketStripView extends StatelessWidget {
  const MarketStripView({super.key, required this.data, this.relAbbr});

  final MarketStripData data;
  final String? relAbbr;

  /// [v] with the quote coin's ticker, or the no-value mark.
  String _price(double? v) {
    if (v == null) return marketStripNoValue;
    final unit = relAbbr == null ? '' : ' $relAbbr';
    return '${formatAmt(v)}$unit';
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final change = data.change24h;
    Color? changeColor;
    String changeText = marketStripNoValue;
    if (change != null) {
      changeText = '${change > 0 ? '+' : ''}${change.toStringAsFixed(2)}%';
      if (change > 0) changeColor = theme.custom.increaseColor;
      if (change < 0) changeColor = theme.custom.decreaseColor;
    }
    final cells = [
      _Cell(
        key: const Key('market-strip-price'),
        label: LocaleKeys.auiMarketPrice.tr(),
        value: _price(data.marketPrice),
      ),
      _Cell(
        key: const Key('market-strip-change'),
        label: LocaleKeys.auiMarketChange24h.tr(),
        value: changeText,
        color: changeColor,
      ),
      _Cell(
        key: const Key('market-strip-best-buy'),
        label: LocaleKeys.auiMarketBestBuy.tr(),
        value: _price(data.bestBuy?.toDouble()),
      ),
      _Cell(
        key: const Key('market-strip-best-sell'),
        label: LocaleKeys.auiMarketBestSell.tr(),
        value: _price(data.bestSell?.toDouble()),
      ),
    ];
    return GradientBorder(
      key: const Key('market-strip'),
      innerColor: dexPageColors.frontPlate,
      gradient: dexPageColors.formPlateGradient,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: LayoutBuilder(
          builder: (context, c) {
            // Four in a row when there is room, otherwise two by two.
            if (c.maxWidth >= 520) {
              return Row(
                children: [for (final cell in cells) Expanded(child: cell)],
              );
            }
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: cells[0]),
                    Expanded(child: cells[1]),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: cells[2]),
                    Expanded(child: cells[3]),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One label and value of the strip.
class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: dexPageColors.inactiveText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: (t.bodyMedium ?? const TextStyle()).copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// The strip for the taker form: sell coin against the coin of the chosen
/// offer, like the order book beside it.
class TakerMarketStrip extends StatelessWidget {
  const TakerMarketStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final coinsRepo = RepositoryProvider.of<CoinsRepo>(context);
    return BlocBuilder<TakerBloc, TakerState>(
      buildWhen: (prev, cur) =>
          prev.sellCoin?.abbr != cur.sellCoin?.abbr ||
          prev.selectedOrder?.coin != cur.selectedOrder?.coin,
      builder: (context, state) {
        final order = state.selectedOrder;
        return MarketStrip(
          base: state.sellCoin,
          rel: order == null ? null : coinsRepo.getCoin(order.coin),
        );
      },
    );
  }
}

/// The strip for the maker form: sell coin against buy coin.
class MakerMarketStrip extends StatelessWidget {
  const MakerMarketStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = RepositoryProvider.of<MakerFormBloc>(context);
    return StreamBuilder<Coin?>(
      initialData: bloc.sellCoin,
      stream: bloc.outSellCoin,
      builder: (context, _) => StreamBuilder<Coin?>(
        initialData: bloc.buyCoin,
        stream: bloc.outBuyCoin,
        builder: (context, _) =>
            MarketStrip(base: bloc.sellCoin, rel: bloc.buyCoin),
      ),
    );
  }
}
