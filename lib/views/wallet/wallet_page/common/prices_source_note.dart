// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// Says where the prices in the asset list come from and how often they
/// refresh: live from Binance, with CoinGecko as the backup, every three
/// minutes (CoinsBloc's price timer).
class PricesSourceNote extends StatelessWidget {
  const PricesSourceNote({super.key});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return Padding(
      key: const Key('prices-source-note'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Text(
        LocaleKeys.auiPricesSource.tr(),
        style: TextStyle(fontSize: 11.5, color: dexPageColors.inactiveText),
      ),
    );
  }
}
