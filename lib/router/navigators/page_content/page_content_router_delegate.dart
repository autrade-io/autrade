import 'package:flutter/material.dart';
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

class PageContentRouterDelegate extends RouterDelegate<AppRoutePath>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<AppRoutePath> {
  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    switch (routingState.selectedMenu) {
      case MainMenuValue.home:
        return const AuLandingPage();
      case MainMenuValue.fiat:
        return ComingSoonPage(
          title: MainMenuValue.fiat.title,
          explainFiat: true,
        );
      case MainMenuValue.dex:
        return const DexPage();
      case MainMenuValue.bridge:
        return ComingSoonPage(title: MainMenuValue.bridge.title);
      case MainMenuValue.marketMakerBot:
        return const MarketMakerBotPage();
      case MainMenuValue.nft:
        return ComingSoonPage(title: MainMenuValue.nft.title);
      case MainMenuValue.settings:
        return SettingsPage(
            selectedMenu: routingState.settingsState.selectedMenu);
      case MainMenuValue.support:
        return SupportPage();
      case MainMenuValue.wallet:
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
