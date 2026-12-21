import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/au_discount_link.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// The AuTrade exchange fee tiers, shown before a trade is confirmed.
/// Rates must match `dex_fee_rate` in the AuTrade build of the swap engine.
class TakerFeeTiers extends StatelessWidget {
  const TakerFeeTiers({super.key});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final themeData = Theme.of(context);
    final labelStyle = theme.custom.tradingFormDetailsLabel;
    // Same size as the Rate and Total fees rows above it.
    final lineStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w400,
      height: 1.4,
    );
    final linkColor = themeData.colorScheme.primary;
    Widget line(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: lineStyle),
    );

    return Column(
      key: const Key('taker-fee-tiers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          LocaleKeys.feeTiersTitle.tr(),
          style: labelStyle.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        line(LocaleKeys.feeTiersStandard.tr()),
        line(LocaleKeys.feeTiersAuProof.tr()),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 10, top: 2),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AuDiscountLink(style: lineStyle),
          ),
        ),
        line(LocaleKeys.feeTiersMaker.tr()),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AuTradePageLink(
            path: '/fees/',
            builder: (context, followLink) => InkWell(
              key: const Key('taker-fee-tiers-details'),
              onTap: followLink,
              mouseCursor: SystemMouseCursors.click,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    LocaleKeys.feeTiersDetails.tr(),
                    style: lineStyle.copyWith(
                      color: linkColor,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: linkColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.open_in_new, size: 14, color: linkColor),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
