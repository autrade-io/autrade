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
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// The opening page of AuTrade. It is the first screen at "/" and the place
/// the logo leads to. It sets out where AuTrade is heading, in plain words,
/// and leads into the wallet. Text only: it changes nothing in the engine.
class AuLandingPage extends StatefulWidget {
  const AuLandingPage({super.key = const Key('au-landing-page')});

  @override
  State<AuLandingPage> createState() => _AuLandingPageState();
}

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

/// The numbered steps of the AuTrade vision, in a row or, when [narrow], a column.
class _VisionSteps extends StatelessWidget {
  const _VisionSteps({required this.narrow});

  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final steps = [
      _StepCard(
        number: 1,
        title: LocaleKeys.auiLandingStep1Title.tr(),
        text: LocaleKeys.auiLandingStep1.tr(),
      ),
      _StepCard(
        number: 2,
        title: LocaleKeys.auiLandingStep2Title.tr(),
        text: LocaleKeys.auiLandingStep2.tr(),
      ),
      _StepCard(
        number: 3,
        title: LocaleKeys.auiLandingStep3Title.tr(),
        text: LocaleKeys.auiLandingStep3.tr(),
        goal: true,
      ),
    ];
    if (narrow) {
      return Column(
        key: const Key('au-landing-steps'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final step in steps) ...[step, const SizedBox(height: 12)],
        ],
      );
    }
    return IntrinsicHeight(
      key: const Key('au-landing-steps'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(child: steps[i]),
          ],
        ],
      ),
    );
  }
}

/// One numbered step card; [goal] marks the last step (the aim).
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.text,
    this.goal = false,
  });

  final int number;
  final String title;
  final String text;

  /// The last step, the long-term goal, gets a stronger gold frame.
  final bool goal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: Key('au-landing-step-$number'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: autradeGold.withValues(alpha: goal ? 0.9 : 0.35),
          width: goal ? 2 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: goal ? autradeGold : autradeGold.withValues(alpha: 0.15),
              border: Border.all(color: autradeGold),
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: goal ? autradeCharcoal : autradeHeadingColor(context),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: autradeHeadingColor(context),
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
          ),
        ],
      ),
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
