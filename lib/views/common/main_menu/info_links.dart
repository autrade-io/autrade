import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// Absolute address of a static page served next to the app, such as
/// `/fees/`. It must be absolute: url_launcher treats a path without a
/// scheme as a route inside the app and refuses to open it in a new tab.
Uri autradePageUri(String path) => Uri.base.resolve(path);

/// Wraps [builder] in a real link to a static page that opens in a new tab,
/// so the wallet session in the current tab stays open.
class AuTradePageLink extends StatelessWidget {
  const AuTradePageLink({super.key, required this.path, required this.builder});

  final String path;
  final Widget Function(BuildContext context, VoidCallback? followLink) builder;

  @override
  Widget build(BuildContext context) {
    return Link(
      uri: autradePageUri(path),
      target: LinkTarget.blank,
      builder: (context, followLink) =>
          builder(context, followLink == null ? null : () => followLink()),
    );
  }
}

class _InfoLink {
  const _InfoLink(this.key, this.path, this.label, this.icon);

  final String key;
  final String path;
  final String label;
  final IconData icon;
}

/// Links to the static AuTrade pages: the help page, the fee rules,
/// the page for AI agents and llms.txt. Styled like the side-menu items.
class InfoLinks extends StatelessWidget {
  const InfoLinks({super.key});

  static const List<_InfoLink> _links = [
    _InfoLink(
      'info-link-help',
      '/help/',
      LocaleKeys.infoLinkHowItWorks,
      Icons.help_outline,
    ),
    _InfoLink(
      'info-link-fees',
      '/fees/',
      LocaleKeys.infoLinkFees,
      Icons.percent,
    ),
    _InfoLink(
      'info-link-agents',
      '/agents/',
      LocaleKeys.infoLinkAgents,
      Icons.smart_toy_outlined,
    ),
    _InfoLink(
      'info-link-llms',
      '/llms.txt',
      LocaleKeys.infoLinkLlms,
      Icons.description_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData themeData = Theme.of(context);
    final Color color = theme.custom.mainMenuItemColor;

    return Column(
      key: const Key('info-links'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 8),
          child: Text(
            LocaleKeys.infoLinksTitle.tr(),
            style: themeData.textTheme.labelSmall?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color.withValues(alpha: 0.7),
            ),
          ),
        ),
        for (final link in _links) _InfoLinkItem(link: link, color: color),
      ],
    );
  }
}

class _InfoLinkItem extends StatelessWidget {
  const _InfoLinkItem({required this.link, required this.color});

  final _InfoLink link;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData themeData = Theme.of(context);
    final TextStyle? textStyle = themeData.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: color,
    );
    final BorderRadius radius = BorderRadius.circular(10);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: themeData.colorScheme.onSurface,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: AuTradePageLink(
          path: link.path,
          builder: (context, followLink) => InkWell(
            key: Key(link.key),
            onTap: followLink,
            customBorder: RoundedRectangleBorder(borderRadius: radius),
            mouseCursor: SystemMouseCursors.click,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
              child: Row(
                children: [
                  Icon(link.icon, size: 20, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      link.label.tr(),
                      style: textStyle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.open_in_new,
                    size: 14,
                    color: color.withValues(alpha: 0.6),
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
