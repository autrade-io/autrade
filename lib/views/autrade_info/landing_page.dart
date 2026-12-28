// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/shared/ui/fit_label_width.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/autrade_info/landing_roadmap.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// The opening page of AuTrade. It is the first screen at "/" and the place
/// the logo leads to. It sets out where AuTrade is heading, in plain words,
/// and leads into the wallet. Text only: it changes nothing in the engine.
class AuLandingPage extends StatefulWidget {
  const AuLandingPage({super.key = const Key('au-landing-page')});

  @override
  State<AuLandingPage> createState() => _AuLandingPageState();
}

/// Keeps the landing page's scroll position.
class _AuLandingPageState extends State<AuLandingPage> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when the language changes.
    EasyLocalization.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool narrow = constraints.maxWidth < 720;
        return Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            key: const Key('au-landing-scroll'),
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(
              narrow ? 12 : 24,
              narrow ? 12 : 24,
              narrow ? 12 : 24,
              96,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Hero(narrow: narrow),
                    const SizedBox(height: 32),
                    AuTitleBar(title: LocaleKeys.auiLandingVisionTitle.tr()),
                    const SizedBox(height: 16),
                    _VisionSteps(narrow: narrow),
                    const SizedBox(height: 16),
                    InfoNote(
                      key: const Key('au-landing-note'),
                      text: LocaleKeys.auiLandingNote.tr(),
                    ),
                    const SizedBox(height: 32),
                    AuTitleBar(
                      title: LocaleKeys.auiLandingPrinciplesTitle.tr(),
                    ),
                    const SizedBox(height: 12),
                    const _Principles(),
                    const SizedBox(height: 28),
                    const Center(child: AuKeyResourcesRow()),
                    const SizedBox(height: 28),
                    const AuDisclaimerNote(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens the Wallet screen from the landing page's buttons.
void _openWallet() => routingState.selectedMenu = MainMenuValue.wallet;

/// Top of the landing page: logo, headline, short text and the buttons.
class _Hero extends StatelessWidget {
  const _Hero({required this.narrow});

  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = autradeHeadingColor(context);
    final openLabel = LocaleKeys.auiLandingOpenWallet.tr();
    final howLabel = LocaleKeys.infoLinkHowItWorks.tr();
    return Container(
      key: const Key('au-landing-hero'),
      padding: EdgeInsets.symmetric(
        horizontal: narrow ? 20 : 48,
        vertical: narrow ? 28 : 48,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: theme.colorScheme.surface,
        border: Border.all(color: autradeGold.withValues(alpha: 0.6)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            autradeGold.withValues(alpha: 0.10),
            theme.colorScheme.surface,
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          AuTradeLogo(height: narrow ? 40 : 56),
          const SizedBox(height: 20),
          Text(
            LocaleKeys.auiLandingKicker.tr().toUpperCase(),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: heading,
              letterSpacing: 2.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          SelectableText(
            LocaleKeys.auiLandingHeadline.tr(),
            key: const Key('au-landing-headline'),
            textAlign: TextAlign.center,
            style:
                (narrow
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.headlineMedium)
                    ?.copyWith(fontWeight: FontWeight.w800, height: 1.25),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SelectableText(
              LocaleKeys.auiLandingLead.tr(),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
          ),
          const SizedBox(height: 28),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              UiPrimaryButton(
                buttonKey: const Key('au-landing-open-wallet'),
                text: openLabel,
                width: fitLabelWidth(context, openLabel, padding: 56),
                backgroundColor: autradeGold,
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  color: autradeCharcoal,
                  fontWeight: FontWeight.w700,
                ),
                onPressed: _openWallet,
              ),
              UiBorderButton(
                key: const Key('au-landing-how-it-works'),
                text: howLabel,
                width: fitLabelWidth(context, howLabel, padding: 56),
                borderColor: autradeGold,
                borderWidth: 2,
                onPressed: () => openAuTradeInfoScreen(SettingsMenuValue.help),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The numbered steps of the AuTrade vision, in a row or, when [narrow], a
/// column. On load step 3 (the goal) has the highlighted look. Tapping a
/// step opens its checklist ([auRoadmap]) and gives only that step the
/// highlighted look; tapping it again closes it and the page is as on load.
class _VisionSteps extends StatefulWidget {
  const _VisionSteps({required this.narrow});

  final bool narrow;

  @override
  State<_VisionSteps> createState() => _VisionStepsState();
}

/// Remembers which vision step is open; at most one at a time.
class _VisionStepsState extends State<_VisionSteps> {
  int? _open;

  /// Opens step [index], or closes it when it is already open.
  void _toggle(int index) =>
      setState(() => _open = _open == index ? null : index);

  @override
  Widget build(BuildContext context) {
    final titles = [
      LocaleKeys.auiLandingStep1Title.tr(),
      LocaleKeys.auiLandingStep2Title.tr(),
      LocaleKeys.auiLandingStep3Title.tr(),
    ];
    final texts = [
      LocaleKeys.auiLandingStep1.tr(),
      LocaleKeys.auiLandingStep2.tr(),
      LocaleKeys.auiLandingStep3.tr(),
    ];
    // One step has the highlighted look: the open one, or step 3 (the goal)
    // when none is open. All others have the plain look.
    final steps = [
      for (var i = 0; i < 3; i++)
        _StepCard(
          number: i + 1,
          title: titles[i],
          text: texts[i],
          goal: _open == null ? i == 2 : _open == i,
          open: _open == i,
          items: auRoadmap[i],
          onTap: () => _toggle(i),
        ),
    ];
    if (widget.narrow) {
      return Column(
        key: const Key('au-landing-steps'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final step in steps) ...[step, const SizedBox(height: 12)],
        ],
      );
    }
    final row = Row(
      // Equal heights while all are closed; an open step grows on its own.
      crossAxisAlignment: _open == null
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(width: 16),
          Expanded(child: steps[i]),
        ],
      ],
    );
    // The same widgets stay in place when a step opens, so keyboard focus
    // stays on the step.
    return IntrinsicHeight(key: const Key('au-landing-steps'), child: row);
  }
}

/// One numbered step card. [goal]: the highlighted look (gold shade,
/// strong frame, filled number); otherwise the plain look (near-white, light
/// frame, outlined number). [open] shows its checklist under the text. No
/// grey hover or press tint; keyboard focus shows as a gold ring.
class _StepCard extends StatefulWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.text,
    required this.items,
    required this.onTap,
    this.goal = false,
    this.open = false,
  });

  final int number;
  final String title;
  final String text;
  final List<AuRoadmapItem> items;
  final VoidCallback onTap;

  /// The highlighted look.
  final bool goal;

  /// Shows the checklist.
  final bool open;

  @override
  State<_StepCard> createState() => _StepCardState();
}

/// Tracks keyboard focus, to draw the focus ring.
class _StepCardState extends State<_StepCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(16);
    final goal = widget.goal;
    // The number is filled gold on the highlighted step only.
    final filled = goal;
    return Semantics(
      button: true,
      expanded: widget.open,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('au-landing-step-${widget.number}'),
          borderRadius: radius,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          onFocusChange: (f) => setState(() => _focused = f),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              // Highlighted: a warm gold shade; plain: the near-white surface.
              color: goal
                  ? Color.alphaBlend(
                      autradeGold.withValues(alpha: 0.10),
                      theme.colorScheme.surface,
                    )
                  : theme.colorScheme.surface,
              borderRadius: radius,
              border: Border.all(
                color: autradeGold.withValues(alpha: goal ? 0.9 : 0.35),
                width: goal ? 2 : 1,
              ),
              boxShadow: [
                const BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
                if (_focused)
                  BoxShadow(
                    color: autradeGold.withValues(alpha: 0.45),
                    spreadRadius: 3,
                  ),
              ],
            ),
            child: Column(
              // Its own height when the row lets it, so an open neighbour
              // does not stretch it.
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled
                            ? autradeGold
                            : autradeGold.withValues(alpha: 0.15),
                        border: Border.all(color: autradeGold),
                      ),
                      child: Text(
                        '${widget.number}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: filled
                              ? autradeCharcoal
                              : autradeHeadingColor(context),
                        ),
                      ),
                    ),
                    const Spacer(),
                    ExcludeSemantics(
                      child: Icon(
                        widget.open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: autradeGold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: autradeHeadingColor(context),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.text,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
                ),
                if (widget.open) ...[
                  const SizedBox(height: 14),
                  _Checklist(number: widget.number, items: widget.items),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The checklist of one step: a ticked box for what is done, an empty box
/// for what is still to come.
class _Checklist extends StatelessWidget {
  const _Checklist({required this.number, required this.items});

  final int number;
  final List<AuRoadmapItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.45);
    return Column(
      key: Key('au-landing-checklist-$number'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label: item.done
                        ? LocaleKeys.auiRoadmapDone.tr()
                        : LocaleKeys.auiRoadmapNotYet.tr(),
                    child: Icon(
                      item.done
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      key: Key(
                        item.done
                            ? 'au-roadmap-done-${item.textKey}'
                            : 'au-roadmap-todo-${item.textKey}',
                      ),
                      size: 20,
                      color: autradeGold,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.textKey.tr(), style: body)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The list of principles, each with an icon.
class _Principles extends StatelessWidget {
  const _Principles();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final rows = [
      (Icons.key_rounded, LocaleKeys.auiLandingPrinciple1.tr()),
      (Icons.code_rounded, LocaleKeys.auiLandingPrinciple2.tr()),
      (Icons.smart_toy_outlined, LocaleKeys.auiLandingPrinciple3.tr()),
    ];
    return Column(
      key: const Key('au-landing-principles'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, text) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: autradeGold),
                const SizedBox(width: 12),
                Expanded(child: SelectableText(text, style: body)),
              ],
            ),
          ),
      ],
    );
  }
}
