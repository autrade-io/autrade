import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/bloc/taker_form/taker_bloc.dart';
import 'package:web_dex/bloc/taker_form/taker_state.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/views/dex/market_strip/market_strip.dart';
import 'package:web_dex/views/dex/simple/confirm/taker_order_confirmation.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_form_columns.dart';
import 'package:web_dex/views/dex/simple/form/tables/coins_table/taker_sell_coins_table.dart';
import 'package:web_dex/views/dex/simple/form/tables/orders_table/taker_orders_table.dart';
import 'package:web_dex/views/dex/simple/form/taker/taker_form_content.dart';
import 'package:web_dex/views/dex/simple/form/taker/taker_order_book.dart';

class TakerFormLayout extends StatelessWidget {
  const TakerFormLayout({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<TakerBloc, TakerState, TakerStep>(
      selector: (state) => state.step,
      builder: (context, step) {
        return step == TakerStep.confirm
            // AuTrade: the confirmation scrolls on its own, so it gets a bounded height.
            ? const BoundedConfirmation(child: TakerOrderConfirmation())
            : isMobile
            ? const _TakerFormMobileLayout()
            : _TakerFormDesktopLayout();
      },
    );
  }
}

class _TakerFormDesktopLayout extends StatefulWidget {
  @override
  State<_TakerFormDesktopLayout> createState() =>
      _TakerFormDesktopLayoutState();
}

class _TakerFormDesktopLayoutState extends State<_TakerFormDesktopLayout> {
  late final ScrollController _mainScrollController;
  late final ScrollController _orderbookScrollController;

  @override
  void initState() {
    super.initState();
    _mainScrollController = ScrollController();
    _orderbookScrollController = ScrollController();
    _mainScrollController.addListener(_onScroll);
    _orderbookScrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _mainScrollController.removeListener(_onScroll);
    _orderbookScrollController.removeListener(_onScroll);
    _mainScrollController.dispose();
    _orderbookScrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Dismiss keyboard when user starts scrolling
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    // AuTrade: the swap card and the order book side by side, shrinking together.
    return DexFormColumns(
      formScrollKey: const Key('taker-form-layout-scroll'),
      formScrollController: _mainScrollController,
      orderbookScrollController: _orderbookScrollController,
      formScrollbar: (child) => DexScrollbar(
        scrollController: _mainScrollController,
        isMobile: isMobile,
        child: child,
      ),
      form: Stack(
        clipBehavior: Clip.none,
        children: [
          const TakerFormContent(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 52, 16, 0),
            child: TakerSellCoinsTable(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 167, 16, 0),
            child: TakerOrdersTable(),
          ),
        ],
      ),
      orderbook: const TakerOrderbook(),
      marketStrip: const TakerMarketStrip(),
    );
  }
}

class _TakerFormMobileLayout extends StatefulWidget {
  const _TakerFormMobileLayout();

  @override
  State<_TakerFormMobileLayout> createState() => _TakerFormMobileLayoutState();
}

class _TakerFormMobileLayoutState extends State<_TakerFormMobileLayout> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Dismiss keyboard when user starts scrolling
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    // AuTrade: the page scrolls; the form keeps its natural height.
    return KeyedSubtree(
      key: const Key('taker-form-layout-scroll'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: autradeSwapFormWidth),
        child: Stack(
          children: [
            const Column(
              children: [
                TakerFormContent(),
                SizedBox(height: 22),
                TakerMarketStrip(),
                SizedBox(height: 16),
                TakerOrderbook(),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 52, 16, 0),
              child: TakerSellCoinsTable(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 167, 16, 0),
              child: TakerOrdersTable(),
            ),
          ],
        ),
      ),
    );
  }
}
