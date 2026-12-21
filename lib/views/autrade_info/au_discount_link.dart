import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/settings_menu_value.dart';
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
