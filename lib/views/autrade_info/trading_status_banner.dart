// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/services/swap_leave_guard/swap_leave_guard.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// A thin strip at the top of every screen that says where trading stands:
/// with trading on, that this is a preview on real networks where swaps use
/// real money, so small amounts only; with trading off, that it is off.
///
/// Agents get the same status as data in `/fees/fees.json`
/// (`trading_status`) and in `/llms.txt`.
class TradingStatusBanner extends StatelessWidget {
  const TradingStatusBanner({super.key, this.enabled = autradeTradingEnabled});

  /// Whether trading is on. Taken from the build by default.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final textColor = dexPageColors.activeText;
    // On a phone the banner is one short line; Details opens the full story.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final full = enabled
        ? LocaleKeys.auiRealMoneyBanner.tr()
        : LocaleKeys.auiTradingOffBanner.tr();
    final short = enabled
        ? LocaleKeys.auiRealMoneyShort.tr()
        : LocaleKeys.auiTradingOffShort.tr();
    final message = narrow ? short : full;
    return Semantics(
      container: true,
      label: full,
      child: Container(
        key: Key(enabled ? 'real-money-banner' : 'trading-status-banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.16),
          border: Border(
            bottom: BorderSide(color: Colors.amber.withValues(alpha: 0.45)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              enabled ? Icons.warning_amber_rounded : Icons.info_outline,
              size: 18,
              color: Colors.amber,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: narrow ? 1 : null,
                overflow: narrow ? TextOverflow.ellipsis : null,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: textColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const Key('trading-status-details'),
              onPressed: () => openAuTradeInfoScreen(SettingsMenuValue.help),
              child: Text(LocaleKeys.auiTradingOffDetails.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short line under the status strip while a swap runs in this tab: the
/// swap needs the tab, so it asks to keep it open. Shown on the web only,
/// where closing the tab stops the swap.
class ActiveSwapBanner extends StatelessWidget {
  const ActiveSwapBanner({super.key, this.web = kIsWeb});

  /// Whether the app runs in a browser tab. Taken from the build by default.
  final bool web;

  @override
  Widget build(BuildContext context) {
    if (!web) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: SwapLeaveGuard.active,
      builder: (context, active, _) {
        if (!active) return const SizedBox.shrink();
        EasyLocalization.of(context);
        return Container(
          key: const Key('active-swap-banner'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.10),
            border: Border(
              bottom: BorderSide(color: Colors.amber.withValues(alpha: 0.45)),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.tab_outlined, size: 16, color: Colors.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  LocaleKeys.auiSwapKeepTabOpen.tr(),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: dexPageColors.activeText,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
