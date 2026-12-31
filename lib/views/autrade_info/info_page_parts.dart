// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

/// Card that holds one AuTrade info screen inside the app, styled like the
/// other settings pages.
class InfoPageCard extends StatelessWidget {
  const InfoPageCard({
    super.key,
    required this.title,
    required this.children,
    this.titleTrailing,
  });

  final String title;
  final List<Widget> children;

  /// Shown next to the heading, or under it when the screen is narrow.
  final Widget? titleTrailing;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: theme.colorScheme.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // AuTrade: an aurumcoin.com style title bar, a gold line on each
          // side of the title, drawn in code (no images).
          AuTitleBar(title: title),
          if (titleTrailing != null) ...[
            const SizedBox(height: 8),
            Center(child: titleTrailing!),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// A heading with paragraphs and optional bullet points under it.
class InfoSection extends StatelessWidget {
  const InfoSection({
    super.key,
    required this.title,
    this.paragraphs = const [],
    this.bullets = const [],
    this.child,
  });

  final String title;
  final List<String> paragraphs;
  final List<String> bullets;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final paragraph in paragraphs)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SelectableText(paragraph, style: body),
            ),
          for (final bullet in bullets)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: body),
                  Expanded(child: SelectableText(bullet, style: body)),
                ],
              ),
            ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

/// Highlighted note, used for the early-preview notice and disclaimers.
/// Styled like the Disclaimer box on aurumcoin.com: a light panel with a thin
/// border and a gold bar on the start side. An optional bold [label] leads
/// the text, as in "Disclaimer:".
class InfoNote extends StatelessWidget {
  const InfoNote({super.key, required this.text, this.label});

  final String text;
  final String? label;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final bool dark = theme.brightness == Brightness.dark;
    final style = theme.textTheme.bodyMedium?.copyWith(
      height: 1.6,
      color: dark ? const Color(0xFFE3E3E3) : const Color(0xFF444444),
    );
    final edge = dark ? const Color(0x1FFFFFFF) : const Color(0xFFE5E5E5);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: dark ? const Color(0x0AFFFFFF) : const Color(0xFFF9F9F9),
        border: BorderDirectional(
          start: BorderSide(
            color: dark ? autradeGold : autradeGoldDeep,
            width: 5,
          ),
          top: BorderSide(color: edge),
          end: BorderSide(color: edge),
          bottom: BorderSide(color: edge),
        ),
      ),
      child: SelectableText.rich(
        TextSpan(
          style: style,
          children: [
            if (label != null)
              TextSpan(
                text: '${label!} ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            TextSpan(text: text),
          ],
        ),
      ),
    );
  }
}

/// The short disclaimer at the end of a page, as on aurumcoin.com.
class AuDisclaimerNote extends StatelessWidget {
  const AuDisclaimerNote({super.key = const Key('au-disclaimer')});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return InfoNote(
      label: LocaleKeys.auiDisclaimerLabel.tr(),
      text: LocaleKeys.auiDisclaimerText.tr(),
    );
  }
}

/// Two-column rows of label and value.
class InfoTable extends StatelessWidget {
  const InfoTable({super.key, required this.rows, this.valueWidgets});

  final List<(String, String)> rows;

  /// Widgets that replace the text of some values, by row label.
  final Map<String, Widget>? valueWidgets;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final divider = theme.dividerColor.withValues(alpha: 0.3);
    return Column(
      children: [
        for (final (label, value) in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divider)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Text(label, style: theme.textTheme.bodyMedium),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child:
                      valueWidgets?[label] ??
                      SelectableText(
                        value,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A link to a static page or file, opened in a new browser tab.
class InfoFileLink extends StatelessWidget {
  const InfoFileLink({super.key, required this.label, required this.path});

  final String label;
  final String path;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return AuTradePageLink(
      path: path,
      builder: (context, followLink) => InkWell(
        key: Key('info-file-link-$path'),
        onTap: followLink,
        mouseCursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: color,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.open_in_new, size: 14, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Open the full page" link at the bottom of each info screen.
class InfoFullPageLink extends StatelessWidget {
  const InfoFullPageLink({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: InfoFileLink(label: LocaleKeys.auiFullPage.tr(), path: path),
    );
  }
}

/// A page title between two gold lines, as on aurumcoin.com. The lines fade
/// out toward the edges.
class AuTitleBar extends StatelessWidget {
  const AuTitleBar({super.key, required this.title, this.compact = false});

  final String title;

  /// A smaller title with less room around it, for working screens (Wallet,
  /// Swap), so balances and swap fields keep their place on a phone.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = autradeHeadingColor(context);
    // One gold fade line beside the title; [leading] picks the side it fades from.
    Widget line(bool leading) {
      final colors = [autradeGold.withValues(alpha: 0), autradeGold, heading];
      return Expanded(
        child: Container(
          height: 2,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(1),
            gradient: LinearGradient(
              colors: leading ? colors : colors.reversed.toList(),
            ),
          ),
        ),
      );
    }

    // Leave room for a short line on each side, so a long title wraps on a
    // phone instead of overflowing.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        key: const Key('au-title-bar'),
        children: [
          line(true),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth.isFinite
                    ? (constraints.maxWidth - 80).clamp(40, double.infinity)
                    : double.infinity,
              ),
              child: SelectableText(
                title,
                textAlign: TextAlign.center,
                style:
                    (compact
                            ? theme.textTheme.titleMedium
                            : theme.textTheme.titleLarge)
                        ?.copyWith(fontWeight: FontWeight.w700, color: heading),
              ),
            ),
          ),
          line(false),
        ],
      ),
    );
  }
}

/// AurumCoin's key links, in the order aurumcoin.com shows them, as a compact
/// row of gold-outlined chips that open in a new tab. People and agents see
/// the sources of truth at once.
class AuKeyResourcesRow extends StatelessWidget {
  const AuKeyResourcesRow({super.key});

  static const List<(String, String)> links = [
    (
      LocaleKeys.auiKeyResSource,
      'https://github.com/aurumcoin-au/Aurumcoin-AU',
    ),
    (LocaleKeys.auiKeyResExplorer, 'https://explorer.autrade.io'),
    (LocaleKeys.auiKeyResWallets, 'https://www.aurumcoin.com/resources/'),
    (LocaleKeys.auiKeyResWebsite, 'https://www.aurumcoin.com/'),
  ];

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final link = autradeLinkColor(context);
    return Padding(
      key: const Key('au-key-resources'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            LocaleKeys.auiKeyResourcesTitle.tr(),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final (label, url) in links)
            AuTradePageLink(
              key: Key('au-key-resource-$url'),
              path: url,
              builder: (context, followLink) => InkWell(
                onTap: followLink,
                borderRadius: BorderRadius.circular(14),
                hoverColor: autradeGold.withValues(alpha: 0.12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: autradeGoldDeep),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label.tr(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: link,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.open_in_new, size: 12, color: link),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
