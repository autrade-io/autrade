import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/views/main_layout/widgets/language_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/trading_status/trading_status_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/shared/widgets/hidden_with_wallet.dart';
import 'package:web_dex/shared/widgets/hidden_without_wallet.dart';
import 'package:web_dex/views/settings/widgets/general_settings/import_swaps.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_download_logs.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_hide_balances.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_licenses.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_manage_diagnostic_logging.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_manage_test_coins.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_manage_trading_bot.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_reset_activated_coins.dart';
import 'package:web_dex/views/settings/widgets/general_settings/settings_theme_switcher.dart';
import 'package:web_dex/views/settings/widgets/general_settings/show_swap_data.dart';
import 'package:web_dex/model/autrade/trading_status.dart';

class GeneralSettings extends StatelessWidget {
  const GeneralSettings({super.key});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so the title follows a language change.
    EasyLocalization.of(context);
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // AuTrade: the same gold title as How it works, Fees and the AU
        // fee discount page.
        AuTitleBar(title: LocaleKeys.settingsMenuGeneral.tr()),
        const SizedBox(height: 12),
        if (isMobile) const SizedBox(height: 8),
        if (isMobile && localeList.length > 1) ...[
          const SettingsLanguagePicker(),
          const SizedBox(height: 16),
        ],
        const SettingsThemeSwitcher(),
        const SizedBox(height: 25),
        const SettingsHideBalances(),
        const SizedBox(height: 25),
        const SettingsManageTestCoins(),
        const SizedBox(height: 25),
        // AuTrade: no option to allow weak wallet passwords.
        // AuTrade: the trading bot is hidden in phase A.
        if (autradeTradingBotAvailable &&
            context.watch<TradingStatusBloc>().state.isEnabled)
          const HiddenWithoutWallet(
            isHiddenForHw: true,
            child: SettingsManageTradingBot(),
          ),
        const SizedBox(height: 25),
        const SettingsManageDiagnosticLogging(),
        const SizedBox(height: 25),
        const SettingsLicenses(),
        const SizedBox(height: 25),
        const HiddenWithoutWallet(
          showWhenNoWalletInDebugMode: true,
          child: SettingsDownloadLogs(),
        ),
        const SizedBox(height: 25),
        const HiddenWithWallet(child: SettingsResetActivatedCoins()),
        const SizedBox(height: 25),
        const HiddenWithoutWallet(isHiddenForHw: true, child: ShowSwapData()),
        const HiddenWithoutWallet(isHiddenForHw: true, child: ImportSwaps()),
      ],
    );
    // On a phone the page already sits in a card (SettingsContentWrapper);
    // on a computer it gets the same card as the info pages.
    if (isMobile) return column;
    return Container(
      key: const Key('general-settings-card'),
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).colorScheme.surface,
      ),
      child: column,
    );
  }
}
