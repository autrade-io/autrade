import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// A thin strip at the top of every screen that says this build cannot
/// trade yet and why. It hides itself once trading is turned on.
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
    if (enabled) return const SizedBox.shrink();
    final textColor = dexPageColors.activeText;
    // On a phone the banner is one short line; Details opens the full story.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final message = narrow
        ? LocaleKeys.auiTradingOffShort.tr()
        : LocaleKeys.auiTradingOffBanner.tr();
    return Semantics(
      container: true,
      label: LocaleKeys.auiTradingOffBanner.tr(),
      child: Container(
        key: const Key('trading-status-banner'),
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
            const Icon(Icons.info_outline, size: 18, color: Colors.amber),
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
