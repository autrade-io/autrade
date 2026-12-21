import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/utils/utils.dart';

/// Shown in place of any feature that AuTrade has not built yet.
///
/// It replaces third-party services from the original wallet (fiat on-ramp,
/// bridge, NFTs) with a link to the coming-soon page on the AuTrade website.
class ComingSoonPage extends StatefulWidget {
  const ComingSoonPage({super.key, this.title});

  final String? title;

  @override
  State<ComingSoonPage> createState() => _ComingSoonPageState();
}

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
                  if (title != null)
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    LocaleKeys.comingSoon.tr(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: const Color(0xFFC59B27),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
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
                  child: Icon(Icons.circle, size: 6, color: Color(0xFFC59B27)),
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
