import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_form_columns.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/bloc/dex_tab_bar/dex_tab_bar_bloc.dart';
import 'package:web_dex/blocs/maker_form_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/model/authorize_mode.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/views/dex/market_strip/market_strip.dart';
import 'package:web_dex/views/dex/simple/confirm/maker_order_confirmation.dart';
import 'package:web_dex/views/dex/simple/form/maker/maker_form_buy_coin_table.dart';
import 'package:web_dex/views/dex/simple/form/maker/maker_form_content.dart';
import 'package:web_dex/views/dex/simple/form/maker/maker_form_orderbook.dart';
import 'package:web_dex/views/dex/simple/form/maker/maker_form_sell_coin_table.dart';

class MakerFormLayout extends StatefulWidget {
  const MakerFormLayout();

  @override
  State<MakerFormLayout> createState() => _MakerFormLayoutState();
}

class _MakerFormLayoutState extends State<MakerFormLayout> {
  @override
  void initState() {
    final makerFormBloc = RepositoryProvider.of<MakerFormBloc>(context);
    makerFormBloc.setDefaultSellCoin();
    _consumeRouteParameters();

    super.initState();
  }

  void _consumeRouteParameters() {
    final makerFormBloc = RepositoryProvider.of<MakerFormBloc>(context);
    final coinsRepository = RepositoryProvider.of<CoinsRepo>(context);

    if (routingState.dexState.orderType != 'taker') {
      if (routingState.dexState.fromCurrency.isNotEmpty) {
        final Coin? sellCoin = coinsRepository.getCoin(
          routingState.dexState.fromCurrency,
        );

        if (sellCoin != null) {
          makerFormBloc.sellCoin = sellCoin;

          if (routingState.dexState.fromAmount.isNotEmpty) {
            makerFormBloc.setSellAmount(routingState.dexState.fromAmount);
          }
        }
      }

      if (routingState.dexState.toCurrency.isNotEmpty) {
        final Coin? buyCoin = coinsRepository.getCoin(
          routingState.dexState.toCurrency,
        );

        if (buyCoin != null) {
          makerFormBloc.buyCoin = buyCoin;

          if (routingState.dexState.toAmount.isNotEmpty) {
            makerFormBloc.setBuyAmount(routingState.dexState.toAmount);
          }
        }
      }

      routingState.dexState.clearDexParams();
    }
  }

  @override
  Widget build(BuildContext context) {
    final DexTabBarBloc bloc = context.read<DexTabBarBloc>();
    final makerFormBloc = RepositoryProvider.of<MakerFormBloc>(context);

    return BlocListener<AuthBloc, AuthBlocState>(
      listener: (context, state) {
        if (state.mode == AuthorizeMode.noLogin) {
          makerFormBloc.showConfirmation = false;
        }
      },
      child: StreamBuilder<bool>(
        initialData: makerFormBloc.showConfirmation,
        stream: makerFormBloc.outShowConfirmation,
        builder: (context, snapshot) {
          if (snapshot.data == true) {
            // AuTrade: the confirmation scrolls on its own, so it gets a bounded height.
            return BoundedConfirmation(
              child: MakerOrderConfirmation(
                onCreateOrder: () => bloc.add(const TabChanged(2)),
                onCancel: () {
                  makerFormBloc.showConfirmation = false;
                },
              ),
            );
          }

          return isMobile
              ? const _MakerFormMobileLayout()
              : const _MakerFormDesktopLayout();
        },
      ),
    );
  }
}

class _MakerFormDesktopLayout extends StatefulWidget {
  const _MakerFormDesktopLayout();

  @override
  State<_MakerFormDesktopLayout> createState() =>
      _MakerFormDesktopLayoutState();
}

class _MakerFormDesktopLayoutState extends State<_MakerFormDesktopLayout> {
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
      formScrollKey: const Key('maker-form-layout-scroll'),
      formScrollController: _mainScrollController,
      orderbookScrollController: _orderbookScrollController,
      formScrollbar: (child) => DexScrollbar(
        scrollController: _mainScrollController,
        isMobile: isMobile,
        child: child,
      ),
      form: const Stack(
        clipBehavior: Clip.none,
        children: [
          MakerFormContent(),
          MakerFormSellCoinTable(),
          MakerFormBuyCoinTable(),
        ],
      ),
      orderbook: const MakerFormOrderbook(),
      marketStrip: const MakerMarketStrip(),
    );
  }
}

class _MakerFormMobileLayout extends StatefulWidget {
  const _MakerFormMobileLayout();

  @override
  State<_MakerFormMobileLayout> createState() => _MakerFormMobileLayoutState();
}

class _MakerFormMobileLayoutState extends State<_MakerFormMobileLayout> {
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
      key: const Key('maker-form-layout-scroll'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: autradeSwapFormWidth),
        child: const Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MakerFormContent(),
                SizedBox(height: 22),
                MakerMarketStrip(),
                SizedBox(height: 16),
                MakerFormOrderbook(),
              ],
            ),
            MakerFormSellCoinTable(),
            MakerFormBuyCoinTable(),
          ],
        ),
      ),
    );
  }
}
