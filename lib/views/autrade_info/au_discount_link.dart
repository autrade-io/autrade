import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// Opens the AU discount screen, where a user proves they hold AU.
class AuDiscountLink extends StatelessWidget {
  const AuDiscountLink({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final color = Theme.of(context).colorScheme.primary;
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    return InkWell(
      key: const Key('au-discount-link'),
      onTap: () => openAuTradeInfoScreen(SettingsMenuValue.auDiscount),
      mouseCursor: SystemMouseCursors.click,
      child: Text(
        LocaleKeys.auiAuLink.tr(),
        style: base?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: color,
        ),
      ),
    );
  }
}

/// A highlighted box that explains the AU discount in one line and opens
/// the AU discount screen. Used at the top of the Fees screen.
class AuDiscountBox extends StatelessWidget {
  const AuDiscountBox({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Container(
      key: const Key('au-discount-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: autradeGold.withValues(alpha: 0.10),
        border: Border.all(color: autradeGold.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleKeys.auiAuIntro.tr(),
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 8),
          const AuDiscountLink(),
        ],
      ),
    );
  }
}
