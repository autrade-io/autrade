import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/blocs/orderbook_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/model/orderbook/order.dart';
import 'package:web_dex/model/orderbook/orderbook.dart';
import 'package:web_dex/model/orderbook_model.dart';
import 'package:web_dex/shared/ui/gradient_border.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_error_message.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_table.dart';
import 'package:web_dex/views/dex/orderbook/orderbook_table_title.dart';
import 'package:web_dex/model/autrade/trading_status.dart';

class OrderbookView extends StatefulWidget {
  const OrderbookView({
    required this.base,
    required this.rel,
    this.myOrder,
    this.selectedOrderUuid,
    this.onBidClick,
    this.onAskClick,
  });

  final Coin? base;
  final Coin? rel;
  final Order? myOrder;
  final String? selectedOrderUuid;
  final Function(Order)? onBidClick;
  final Function(Order)? onAskClick;

  @override
  State<OrderbookView> createState() => _OrderbookViewState();
}

class _OrderbookViewState extends State<OrderbookView> {
  late OrderbookModel _model;

  @override
  void initState() {
    _model = OrderbookModel(
      base: widget.base,
      rel: widget.rel,
      orderBookRepository: RepositoryProvider.of<OrderbookBloc>(context),
    );

    super.initState();
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OrderbookView oldWidget) {
    if (widget.base != oldWidget.base) _model.base = widget.base;
    if (widget.rel != oldWidget.rel) _model.rel = widget.rel;

    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<OrderbookResult?>(
      initialData: _model.response,
      stream: _model.outResponse,
      builder: (context, snapshot) {
        if (!_model.isComplete) return const _OrderbookPairHint();

        final OrderbookResult? result = snapshot.data;

        if (result == null) {
          return const Center(child: UiSpinner());
        }

        if (result.hasError) {
          // AuTrade: while trading is off the network is not up yet, so
          // this is expected; say so calmly instead of showing an error.
          if (!autradeTradingEnabled) return const OrderbookNetworkOff();
          return OrderbookErrorMessage(
            result.error ?? LocaleKeys.orderBookFailedLoadError.tr(),
            onReloadClick: _model.reload,
          );
        }

        final response = result.response;
        if (response == null) {
          return const Center(child: UiSpinner());
        }

        final Orderbook orderbook = Orderbook.fromSdkResponse(response);
        if (orderbook.asks.isEmpty && orderbook.bids.isEmpty) {
          return const _OrderbookPairHint(empty: true);
        }

        return GradientBorder(
          innerColor: dexPageColors.frontPlate,
          gradient: dexPageColors.formPlateGradient,
          child: Container(
            constraints: BoxConstraints(maxWidth: theme.custom.dexFormWidth),
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 16.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: OrderbookTableTitle(
                    LocaleKeys.orderBook.tr(),
                    titleTextSize: 14,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: OrderbookTable(
                    orderbook,
                    myOrder: widget.myOrder,
                    selectedOrderUuid: widget.selectedOrderUuid,
                    onAskClick: widget.onAskClick,
                    onBidClick: widget.onBidClick,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Shown in place of the order book until both coins of the pair are known,
/// so people can see where the order book lives on the swap screen.
/// The order book panel with one line of text in place of the table: which
/// pair to pick, or, with [empty], that nobody has posted an offer yet. Laid
/// out like the table, from the top, so the text is never cut off.
class _OrderbookPairHint extends StatelessWidget {
  const _OrderbookPairHint({this.empty = false});

  final bool empty;

  @override
  Widget build(BuildContext context) {
    return GradientBorder(
      key: Key(empty ? 'orderbook-empty' : 'orderbook-pair-hint'),
      innerColor: dexPageColors.frontPlate,
      gradient: dexPageColors.formPlateGradient,
      child: Container(
        constraints: BoxConstraints(maxWidth: theme.custom.dexFormWidth),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: OrderbookTableTitle(
                LocaleKeys.orderBook.tr(),
                titleTextSize: 14,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
              child: Text(
                empty
                    ? LocaleKeys.auiOrderBookEmpty.tr()
                    : LocaleKeys.orderBookPickPair.tr(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown in place of the order book while trading is off and AuTrade's own
/// network is not up yet.
class OrderbookNetworkOff extends StatelessWidget {
  const OrderbookNetworkOff({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Padding(
      key: const Key('orderbook-network-off'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.schedule,
            size: 18,
            color: theme.textTheme.bodyMedium?.color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              LocaleKeys.orderbookNetworkOff.tr(),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
