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
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SelectableText(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: autradeHeadingColor(context),
                ),
              ),
              if (titleTrailing != null) titleTrailing!,
            ],
          ),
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

/// Highlighted note, used for the early-preview notice.
class InfoNote extends StatelessWidget {
  const InfoNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        border: BorderDirectional(
          start: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: SelectableText(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
      ),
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
