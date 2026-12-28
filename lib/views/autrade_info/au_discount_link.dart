// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/au_discount_page.dart'
    show auScrollToSale;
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

/// "Your current fee: 0.10%" next to the Fees heading. It opens the AU
/// discount screen. With a verified AU discount it shows 0.05% in AuTrade
/// gold when the swap engine applies it.
class AuCurrentFeeLine extends StatefulWidget {
  const AuCurrentFeeLine({super.key});

  @override
  State<AuCurrentFeeLine> createState() => _AuCurrentFeeLineState();
}

/// Refreshes the AU proof once after the first frame.
class _AuCurrentFeeLineState extends State<AuCurrentFeeLine> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final AuthBloc auth;
      final KomodoDefiSdk sdk;
      try {
        auth = context.read<AuthBloc>();
        sdk = context.read<KomodoDefiSdk>();
      } catch (_) {
        return;
      }
      if (auth.state.currentUser == null) return;
      AuDiscountKeeper.instance.refresh(sdk);
    });
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return ValueListenableBuilder<AuDiscountProof?>(
      valueListenable: auDiscountProof,
      builder: (context, proof, _) {
        final verified = proof != null && proof.discountAt(DateTime.now());
        final theme = Theme.of(context);
        final color = verified
            ? autradeHeadingColor(context)
            : theme.colorScheme.primary;
        final rate = verified ? '0.05%' : '0.10%';
        return InkWell(
          key: Key(verified ? 'au-current-fee-gold' : 'au-current-fee'),
          onTap: () => openAuTradeInfoScreen(SettingsMenuValue.auDiscount),
          mouseCursor: SystemMouseCursors.click,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (verified) ...[
                Icon(Icons.verified, size: 18, color: color),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  LocaleKeys.auiFeesYourCurrent.tr(args: [rate]),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: color,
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

/// The AU fee discount at the top of the Wallet screen: the user's current
/// fee (gold and 0.05% once verified) and a way to the AU discount screen.
/// It puts AuTrade's own feature first on the main screen.
class AuWalletDiscountCard extends StatelessWidget {
  const AuWalletDiscountCard({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Container(
      key: const Key('au-wallet-discount-card'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: autradeGold.withValues(alpha: 0.8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: autradeGold,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'AU',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: autradeCharcoal,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                LocaleKeys.auiWalletAuTitle.tr(),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: autradeHeadingColor(context),
                ),
              ),
            ],
          ),
          const AuCurrentFeeLine(),
          TextButton.icon(
            key: const Key('au-wallet-get-au'),
            onPressed: () {
              auScrollToSale.value = true;
              openAuTradeInfoScreen(SettingsMenuValue.auDiscount);
            },
            icon: const Icon(Icons.add_circle_outline, size: 18),
            label: Text(LocaleKeys.auiWalletGetAu.tr()),
          ),
        ],
      ),
    );
  }
}
