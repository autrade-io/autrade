// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:async';

import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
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
    // One line of fee text with the shared style.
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
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 10, top: 2),
          child: AuDiscountSwapStatus(style: lineStyle),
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

/// One line on the AU discount for the signed-in trading wallet. Opening the
/// swap form renews a linked address's proof with no new signature; if the
/// relay cannot be reached, the line says the standard rate applies.
/// Trading is never blocked by it.
class AuDiscountSwapStatus extends StatefulWidget {
  const AuDiscountSwapStatus({super.key, this.style});

  final TextStyle? style;

  @override
  State<AuDiscountSwapStatus> createState() => _AuDiscountSwapStatusState();
}

/// Refreshes the AU proof while the swap form is open.
class _AuDiscountSwapStatusState extends State<AuDiscountSwapStatus> {
  Timer? _timer;

  /// Asks the keeper to renew the AU proof when a wallet is signed in.
  void _refresh() {
    if (!mounted) return;
    if (context.read<AuthBloc>().state.currentUser == null) return;
    AuDiscountKeeper.instance.refresh(context.read<KomodoDefiSdk>());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    // While the swap form is open, keep the proof fresh for the engine. The
    // keeper renews only when less than five minutes are left.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final keeper = AuDiscountKeeper.instance;
    return ValueListenableBuilder<String?>(
      valueListenable: keeper.linkedAddress,
      builder: (context, linked, _) => ValueListenableBuilder<String?>(
        valueListenable: keeper.lastIssue,
        builder: (context, issue, _) =>
            ValueListenableBuilder<AuDiscountProof?>(
              valueListenable: auDiscountProof,
              builder: (context, proof, _) {
                final String? text;
                if (proof != null && proof.isValidAt(DateTime.now())) {
                  text = proof.eligible
                      ? (proof.applied
                            ? LocaleKeys.auiAuSwapVerified.tr()
                            : LocaleKeys.auiAuSwapNotVerified.tr())
                      : proof.waitForConfirmations
                      ? LocaleKeys.auiAuSwapRecent.tr()
                      : LocaleKeys.auiAuSwapBelow.tr();
                } else if (linked != null && issue != null) {
                  // Fail open: a service outage or a failed verification
                  // both mean the standard fee, and the swap goes on.
                  text = keeper.lastIssueWasOutage
                      ? LocaleKeys.auiAuSwapUnchecked.tr()
                      : LocaleKeys.auiAuSwapNotVerified.tr();
                } else {
                  text = null;
                }
                if (text == null) return const SizedBox.shrink();
                final verified =
                    proof != null && proof.discountAt(DateTime.now());
                if (!verified) {
                  return Text(
                    text,
                    key: const Key('au-discount-swap-status'),
                    style: widget.style?.copyWith(fontWeight: FontWeight.w600),
                  );
                }
                // A verified discount shows in AuTrade gold with an AU label.
                final gold = autradeHeadingColor(context);
                return Row(
                  key: const Key('au-discount-swap-status'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      key: const Key('au-discount-swap-badge'),
                      margin: const EdgeInsetsDirectional.only(end: 6, top: 1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: gold,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'AU',
                        style: widget.style?.copyWith(
                          color: autradeCharcoal,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        text,
                        style: widget.style?.copyWith(
                          color: gold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
      ),
    );
  }
}
