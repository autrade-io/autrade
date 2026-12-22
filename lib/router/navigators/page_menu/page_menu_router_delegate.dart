import 'package:flutter/material.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/router/routes.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/views/dex/dex_page.dart';
import 'package:web_dex/views/coming_soon/coming_soon_page.dart';
import 'package:web_dex/views/market_maker_bot/market_maker_bot_page.dart';
import 'package:web_dex/views/settings/settings_page.dart';
import 'package:web_dex/views/settings/widgets/support_page/support_page.dart';
import 'package:web_dex/views/wallet/wallet_page/wallet_page.dart';
import 'package:web_dex/views/autrade_info/landing_page.dart';

class PageMenuRouterDelegate extends RouterDelegate<AppRoutePath>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<AppRoutePath> {
  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    const empty = SizedBox();
    switch (routingState.selectedMenu) {
      case MainMenuValue.home:
        return const AuLandingPage();
      case MainMenuValue.wallet:
        return WalletPage(
          coinAbbr: routingState.walletState.selectedCoin,
          action: routingState.walletState.coinsManagerAction,
        );
      case MainMenuValue.fiat:
        return isMobile ? ComingSoonPage(
          title: MainMenuValue.fiat.title,
          explainFiat: true,
        ) : empty;
      case MainMenuValue.dex:
        return isMobile ? const DexPage() : empty;
      case MainMenuValue.bridge:
        return isMobile ? ComingSoonPage(title: MainMenuValue.bridge.title) : empty;
      case MainMenuValue.marketMakerBot:
        return isMobile ? const MarketMakerBotPage() : empty;
      case MainMenuValue.nft:
        return isMobile
            ? ComingSoonPage(title: MainMenuValue.nft.title)
            : empty;
      case MainMenuValue.settings:
        return isMobile
            ? SettingsPage(
                selectedMenu: routingState.settingsState.selectedMenu,
              )
            : empty;
      case MainMenuValue.support:
        return isMobile
            ? WalletPage(
                coinAbbr: routingState.walletState.selectedCoin,
                action: routingState.walletState.coinsManagerAction,
              )
            : SupportPage();
      default:
        return WalletPage(
          coinAbbr: routingState.walletState.selectedCoin,
          action: routingState.walletState.coinsManagerAction,
        );
    }
  }

  @override
  Future<void> setNewRoutePath(AppRoutePath configuration) async {}
}
