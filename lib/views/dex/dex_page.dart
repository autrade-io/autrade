import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/bloc/coins_bloc/coins_repo.dart';
import 'package:web_dex/bloc/dex_tab_bar/dex_tab_bar_bloc.dart';
import 'package:web_dex/bloc/market_maker_bot/market_maker_order_list/market_maker_bot_order_list_repository.dart';
import 'package:web_dex/bloc/settings/settings_repository.dart';
import 'package:web_dex/blocs/trading_entities_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/dex_list_type.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/services/orders_service/my_orders_service.dart';
import 'package:web_dex/shared/ui/clock_warning_banner.dart';
import 'package:web_dex/shared/widgets/hidden_without_wallet.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/common/pages/page_layout.dart';
import 'package:web_dex/views/dex/dex_tab_bar.dart';
import 'package:web_dex/views/dex/entities_list/dex_list_wrapper.dart';
import 'package:web_dex/views/dex/entity_details/trading_details.dart';
import 'package:web_dex/views/wallet/wallet_page/common/zhtlc/zhtlc_configuration_handler.dart';

class DexPage extends StatefulWidget {
  const DexPage({super.key});

  @override
  State<DexPage> createState() => _DexPageState();
}

class _DexPageState extends State<DexPage> {
  bool isTradingDetails = false;

  @override
  void initState() {
    routingState.dexState.addListener(_onRouteChange);
    super.initState();
  }

  @override
  void dispose() {
    routingState.dexState.removeListener(_onRouteChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tradingEntitiesBloc = RepositoryProvider.of<TradingEntitiesBloc>(
      context,
    );
    final coinsRepository = RepositoryProvider.of<CoinsRepo>(context);
    final myOrdersService = RepositoryProvider.of<MyOrdersService>(context);
    final pageContent = MultiBlocProvider(
      providers: [
        BlocProvider<DexTabBarBloc>(
          key: const Key('dex-page'),
          create: (BuildContext context) => DexTabBarBloc(
            RepositoryProvider.of<KomodoDefiSdk>(context),
            tradingEntitiesBloc,
            MarketMakerBotOrderListRepository(
              myOrdersService,
              SettingsRepository(),
              coinsRepository,
              RepositoryProvider.of<KomodoDefiSdk>(context),
            ),
          )..add(const ListenToOrdersRequested()),
        ),
      ],
      child: BlocBuilder<DexTabBarBloc, DexTabBarState>(
        builder: (context, state) {
          // Defensive bounds check for tabIndex
          final bool inRange =
              state.tabIndex >= 0 && state.tabIndex < DexListType.values.length;
          final tab = inRange
              ? DexListType.values[state.tabIndex]
              : DexListType.swap;
          // Explicit mapping: only orders tab shows order entities, all others show swaps
          final kind = switch (tab) {
            DexListType.orders => TradingEntityKind.order,
            DexListType.swap => TradingEntityKind.swap,
            DexListType.inProgress => TradingEntityKind.swap,
            DexListType.history => TradingEntityKind.swap,
          };
          return isTradingDetails
              ? TradingDetails(uuid: routingState.dexState.uuid, kind: kind)
              : _DexContent();
        },
      ),
    );
    return ZhtlcConfigurationHandler(child: pageContent);
  }

  void _onRouteChange() {
    setState(() => isTradingDetails = routingState.dexState.isTradingDetails);
  }
}

class _DexContent extends StatefulWidget {
  @override
  State<_DexContent> createState() => _DexContentState();
}

class _DexContentState extends State<_DexContent> {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DexTabBarBloc, DexTabBarState>(
      builder: (BuildContext context, DexTabBarState state) {
        // AuTrade: the Swap tab scrolls as one page, with its natural height.
        final bool swapTab =
            shouldShowTabContent(state.tabIndex) &&
            DexListType.values[state.tabIndex] == DexListType.swap;
        if (swapTab) {
          return PageLayout(
            scrollsAsPage: true,
            content: Container(
              margin: isMobile ? const EdgeInsets.only(top: 14) : null,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // AuTrade: a soft gold frame, as on the landing page.
              decoration: _swapFrame(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // AuTrade: the page title in the site's gold style.
                  const _SwapTitle(),
                  const HiddenWithoutWallet(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 12.0),
                      child: DexTabBar(),
                    ),
                  ),
                  const ClockWarningBanner(),
                  DexListWrapper(
                    key: Key('dex-list-wrapper-${state.tabIndex}'),
                    DexListType.swap,
                  ),
                ],
              ),
            ),
          );
        }
        return PageLayout(
          content: Flexible(
            child: Container(
              margin: isMobile ? const EdgeInsets.only(top: 14) : null,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // AuTrade: a soft gold frame, as on the landing page.
              decoration: _swapFrame(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // AuTrade: the page title in the site's gold style.
                  const _SwapTitle(),
                  const HiddenWithoutWallet(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 12.0),
                      child: DexTabBar(),
                    ),
                  ),
                  const ClockWarningBanner(),
                  Flexible(
                    child: shouldShowTabContent(state.tabIndex)
                        ? DexListWrapper(
                            key: Key('dex-list-wrapper-${state.tabIndex}'),
                            state.tabIndex >= 0 &&
                                    state.tabIndex < DexListType.values.length
                                ? DexListType.values[state.tabIndex]
                                : DexListType.swap,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// AuTrade: the page's card with a soft gold frame and a light shadow, as
  /// the landing page's cards. Only the look changes.
  BoxDecoration _swapFrame(BuildContext context) {
    final Color? color = _backgroundColor(context);
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18.0),
      border: Border.all(color: autradeGold.withValues(alpha: 0.35)),
      // A shadow under a see-through card would grey its inside, so the
      // shadow is only drawn where the card has its own colour (phones).
      boxShadow: color == null
          ? null
          : const [
              BoxShadow(
                color: Color(0x0F000000),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
    );
  }

  Color? _backgroundColor(BuildContext context) {
    if (isMobile) {
      final ThemeMode mode = theme.mode;
      return mode == ThemeMode.dark ? null : Theme.of(context).cardColor;
    }
    return null;
  }

  bool shouldShowTabContent(int tabIndex) {
    return tabIndex >= 0 && tabIndex < DexListType.values.length;
  }
}

/// AuTrade: "Swap" between two gold lines, the compact size for a working
/// screen.
class _SwapTitle extends StatelessWidget {
  const _SwapTitle();

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return Padding(
      key: const Key('swap-page-title'),
      padding: EdgeInsets.only(top: isMobile ? 4 : 12, bottom: 10),
      child: AuTitleBar(title: LocaleKeys.swap.tr(), compact: true),
    );
  }
}
