import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/views/main_layout/widgets/language_picker.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/bloc/trading_status/trading_status_bloc.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/bloc/settings/settings_bloc.dart';
import 'package:web_dex/bloc/settings/settings_event.dart';
import 'package:web_dex/bloc/settings/settings_state.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/authorize_mode.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';
import 'package:web_dex/views/common/main_menu/main_menu_desktop_item.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/views/common/main_menu/install_app_item.dart';

class MainMenuDesktop extends StatefulWidget {
  @override
  State<MainMenuDesktop> createState() => _MainMenuDesktopState();
}

class _MainMenuDesktopState extends State<MainMenuDesktop> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = context.select(
      (AuthBloc bloc) => bloc.state.mode == AuthorizeMode.logIn,
    );

    return BlocBuilder<AuthBloc, AuthBlocState>(
      builder: (context, state) {
        return BlocBuilder<SettingsBloc, SettingsState>(
          builder: (context, settingsState) {
            final bool isDarkTheme = settingsState.themeMode == ThemeMode.dark;
            final bool isMMBotEnabled =
                autradeTradingBotAvailable &&
                settingsState.mmBotSettings.isMMBotEnabled;
            final bool tradingEnabled = context
                .watch<TradingStatusBloc>()
                .state
                .isEnabled;
            final SettingsBloc settings = context.read<SettingsBloc>();
            final currentWallet = state.currentUser?.wallet;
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

            // The side menu scrolls when the window is too short for it,
            // so its items never overlap. The scrollbar stays visible then,
            // so it is clear that more items sit below.
            return SizedBox(
              height: double.infinity,
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  key: const Key('main-menu-desktop-scroll'),
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Logo section at top
                      Container(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                        child: InkWell(
                          hoverColor: theme.custom.noColor,
                          splashColor: theme.custom.noColor,
                          highlightColor: theme.custom.noColor,
                          // AuTrade: the logo opens the opening page.
                          onTap: () {
                            routingState.selectedMenu = MainMenuValue.home;
                          },
                          child: const AuTradeLogo(height: 32),
                        ),
                      ),

                      // Navigation menu items
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: FocusTraversalGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DesktopMenuDesktopItem(
                                key: const Key('main-menu-wallet'),
                                menu: MainMenuValue.wallet,
                                onTap: onTapItem,
                                isSelected: _checkSelectedItem(
                                  MainMenuValue.wallet,
                                ),
                              ),
                              Tooltip(
                                message: tradingTooltipMessage(),
                                child: DesktopMenuDesktopItem(
                                  key: const Key('main-menu-dex'),
                                  enabled: currentWallet?.isHW != true,
                                  menu: MainMenuValue.dex,
                                  onTap: onTapItem,
                                  isSelected: _checkSelectedItem(
                                    MainMenuValue.dex,
                                  ),
                                ),
                              ),
                              // Buying with a card or bank transfer is a later
                              // phase; the entry opens the coming-soon page,
                              // which explains the plan's phases.
                              DesktopMenuDesktopItem(
                                key: const Key('main-menu-fiat'),
                                menu: MainMenuValue.fiat,
                                onTap: onTapItem,
                                isSelected: _checkSelectedItem(
                                  MainMenuValue.fiat,
                                ),
                              ),
                              // AuTrade: install the site as an app, under
                              // Buy / Sell, until it is installed.
                              const InstallAppDesktopItem(),
                              if (isMMBotEnabled && isAuthenticated)
                                Tooltip(
                                  message: tradingTooltipMessage(),
                                  child: DesktopMenuDesktopItem(
                                    key: const Key(
                                      'main-menu-market-maker-bot',
                                    ),
                                    enabled: currentWallet?.isHW != true,
                                    menu: MainMenuValue.marketMakerBot,
                                    onTap: onTapItem,
                                    isSelected: _checkSelectedItem(
                                      MainMenuValue.marketMakerBot,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Divider(thickness: 1),
                              DesktopMenuDesktopItem(
                                key: const Key('main-menu-settings'),
                                menu: MainMenuValue.settings,
                                onTap: onTapItem,
                                isSelected: _checkSelectedItem(
                                  MainMenuValue.settings,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const InfoLinks(),
                            ],
                          ),
                        ),
                      ),

                      // Bottom section with theme switcher
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        child: Theme(
                          data: isDarkTheme ? newThemeDark : newThemeLight,
                          child: Builder(
                            builder: (context) {
                              final ColorSchemeExtension colorScheme = Theme.of(
                                context,
                              ).extension<ColorSchemeExtension>()!;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (localeList.length > 1) ...[
                                    SideMenuLanguagePicker(
                                      textColor: colorScheme.primary,
                                      thumbBgColor: colorScheme.surfContLow,
                                      backgroundColor: colorScheme.p10,
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  DexThemeSwitcher(
                                    isDarkTheme: isDarkTheme,
                                    lightThemeTitle: LocaleKeys.lightMode.tr(),
                                    darkThemeTitle: LocaleKeys.darkMode.tr(),
                                    buttonKeyValue: 'theme-switcher',
                                    onThemeModeChanged: (mode) {
                                      settings.add(
                                        ThemeModeChanged(
                                          mode: isDarkTheme
                                              ? ThemeMode.light
                                              : ThemeMode.dark,
                                        ),
                                      );
                                    },
                                    switcherStyle: DexThemeSwitcherStyle(
                                      textColor: colorScheme.primary,
                                      thumbBgColor: colorScheme.surfContLow,
                                      switcherBgColor: colorScheme.p10,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void onTapItem(MainMenuValue selectedMenu) {
    routingState.selectedMenu = selectedMenu;
  }

  bool _checkSelectedItem(MainMenuValue menu) {
    return routingState.selectedMenu == menu;
  }
}
