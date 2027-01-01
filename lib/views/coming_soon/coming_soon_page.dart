// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/shared/utils/utils.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// Shown in place of any feature that AuTrade has not built yet.
///
/// It replaces third-party services from the original wallet (fiat on-ramp,
/// bridge, NFTs) with a link to the coming-soon page on the AuTrade website.
class ComingSoonPage extends StatefulWidget {
  const ComingSoonPage({super.key, this.title, this.explainFiat = false});

  final String? title;

  /// Buy / Sell: say in plain words what the page will be, how an outside
  /// provider would handle the money, and what works today.
  final bool explainFiat;

  @override
  State<ComingSoonPage> createState() => _ComingSoonPageState();
}

/// Keeps the page's scroll position.
class _ComingSoonPageState extends State<ComingSoonPage> {
  // A visible scrollbar, so it is clear that the page goes on below.
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final title = widget.title;
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        key: const Key('coming-soon-scroll'),
        controller: _scroll,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // AuTrade: the page title in the gold style of How it
                  // works and Fees (a gold line on each side).
                  if (title != null) AuTitleBar(title: title),
                  const SizedBox(height: 8),
                  // AuTrade: the page's body text colour (dark on light, light
                  // on dark), so it does not read as a second gold title.
                  // (colorScheme.onSurface is the page background in this
                  // theme, so it is not used here.)
                  Text(
                    LocaleKeys.comingSoon.tr(),
                    key: const Key('coming-soon-label'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.textTheme.bodyMedium?.color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.explainFiat)
                    const _FiatExplanation()
                  else
                    Text(
                      LocaleKeys.comingSoonDescription.tr(),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  const SizedBox(height: 20),
                  const _PlanPhases(),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('coming-soon-website'),
                    onPressed: () => launchURLString(comingSoonUrl.toString()),
                    child: Text(LocaleKeys.openAutradeWebsite.tr()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Buy / Sell in plain words: what it will be, who handles the money, that it
/// is not here yet, and a way to Swap today. Names no provider and no date.
class _FiatExplanation extends StatelessWidget {
  const _FiatExplanation();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    return Column(
      key: const Key('fiat-explanation'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(LocaleKeys.auiFiatWhat.tr(), style: body),
        const SizedBox(height: 10),
        Text(LocaleKeys.auiFiatHow.tr(), style: body),
        const SizedBox(height: 10),
        Text(
          LocaleKeys.auiFiatNotYet.tr(),
          style: body?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(LocaleKeys.auiFiatToday.tr(), style: body),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const Key('fiat-go-swap'),
            onPressed: () => routingState.selectedMenu = MainMenuValue.dex,
            icon: const Icon(Icons.swap_horiz, size: 18),
            label: Text(LocaleKeys.auiFiatGoSwap.tr()),
          ),
        ),
      ],
    );
  }
}

/// What works now and what comes later, so a feature that is not here yet
/// (buying with a card, for one) reads as a later phase, not a broken link.
class _PlanPhases extends StatelessWidget {
  const _PlanPhases();

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final phases = [
      LocaleKeys.auiPhaseNow.tr(),
      LocaleKeys.auiPhaseNext.tr(),
      LocaleKeys.auiPhaseLater.tr(),
    ];
    return Container(
      key: const Key('coming-soon-phases'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleKeys.auiPhasesTitle.tr(),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final phase in phases) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(Icons.circle, size: 6, color: Color(0xFFC9A227)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(phase, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
