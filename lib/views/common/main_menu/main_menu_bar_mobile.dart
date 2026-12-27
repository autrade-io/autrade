import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/bloc/settings/settings_bloc.dart';
import 'package:web_dex/bloc/settings/settings_state.dart';
import 'package:web_dex/bloc/trading_status/trading_status_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/views/common/main_menu/main_menu_bar_mobile_item.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/services/install_app/install_app_offer.dart';
import 'package:web_dex/views/common/main_menu/install_app_item.dart';

class MainMenuBarMobile extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final MainMenuValue selected = routingState.selectedMenu;
    final currentWallet = context.watch<AuthBloc>().state.currentUser?.wallet;

    return BlocBuilder<SettingsBloc, SettingsState>(
      builder: (context, state) {
        final bool isMMBotEnabled =
            autradeTradingBotAvailable && state.mmBotSettings.isMMBotEnabled;
        final bool tradingEnabled = context
            .watch<TradingStatusBloc>()
            .state
            .isEnabled;
        final bool isHardwareWallet = currentWallet?.isHW == true;

        String tradingTooltipMessage() {
          if (isHardwareWallet) {
            return LocaleKeys.trezorWalletOnlyTooltip.tr();
          }
          if (!tradingEnabled) {
            return LocaleKeys.tradingDisabledTooltip.tr();
          }
          return '';
        }

        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.currentGlobal.cardColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                offset: const Offset(0, -10),
                blurRadius: 10,
              ),
            ],
          ),
          child: SafeArea(
            child: SizedBox(
              height: 75,
              child: ValueListenableBuilder<InstallOffer>(
                valueListenable: InstallAppController.instance,
                builder: (context, installOffer, _) => Row(
                  mainAxisSize: MainAxisSize.max,
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    // AuTrade: the opening page comes first.
                    Expanded(
                      child: MainMenuBarMobileItem(
                        value: MainMenuValue.home,
                        isActive: selected == MainMenuValue.home,
                      ),
                    ),
                    Expanded(
                      child: MainMenuBarMobileItem(
                        value: MainMenuValue.wallet,
                        isActive: selected == MainMenuValue.wallet,
                      ),
                    ),
                    Expanded(
                      child: Tooltip(
                        message: tradingTooltipMessage(),
                        child: MainMenuBarMobileItem(
                          value: MainMenuValue.dex,
                          enabled: currentWallet?.isHW != true,
                          isActive: selected == MainMenuValue.dex,
                        ),
                      ),
                    ),
                    // Buying with a card is a later phase; this opens the
                    // coming-soon page.
                    Expanded(
                      child: MainMenuBarMobileItem(
                        value: MainMenuValue.fiat,
                        isActive: selected == MainMenuValue.fiat,
                      ),
                    ),
                    // AuTrade: install the site as an app, shown until it is
                    // installed.
                    if (installOffer != InstallOffer.none)
                      const Expanded(child: InstallAppMobileItem()),
                    if (isMMBotEnabled)
                      Expanded(
                        child: Tooltip(
                          message: tradingTooltipMessage(),
                          child: MainMenuBarMobileItem(
                            enabled: currentWallet?.isHW != true,
                            value: MainMenuValue.marketMakerBot,
                            isActive: selected == MainMenuValue.marketMakerBot,
                          ),
                        ),
                      ),
                    Expanded(
                      child: MainMenuBarMobileItem(
                        value: MainMenuValue.settings,
                        isActive: selected == MainMenuValue.settings,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
