import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// The AuTrade exchange fee tiers, shown before a trade is confirmed.
/// Rates must match `dex_fee_rate` in the AuTrade build of the swap engine.
class TakerFeeTiers extends StatelessWidget {
  const TakerFeeTiers({super.key});

  @override
  Widget build(BuildContext context) {
    final labelStyle = theme.custom.tradingFormDetailsLabel;
    final smallStyle = Theme.of(context).textTheme.bodySmall;
    return Column(
      key: const Key('taker-fee-tiers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(LocaleKeys.feeTiersTitle.tr(), style: labelStyle),
        const SizedBox(height: 2),
        Text(LocaleKeys.feeTiersStandard.tr(), style: smallStyle),
        Text(LocaleKeys.feeTiersAuProof.tr(), style: smallStyle),
        Text(LocaleKeys.feeTiersMaker.tr(), style: smallStyle),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AuTradePageLink(
            path: '/fees/',
            builder: (context, followLink) => TextButton(
              key: const Key('taker-fee-tiers-details'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: followLink,
              child: Text(LocaleKeys.feeTiersDetails.tr(), style: smallStyle),
            ),
          ),
        ),
      ],
    );
  }
}
