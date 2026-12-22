import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import 'package:web_dex/shared/ui/unmirrored_icons.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/services/feedback/feedback_service.dart';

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
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return Link(
      uri: autradePageUri(path),
      target: LinkTarget.blank,
      builder: (context, followLink) =>
          builder(context, followLink == null ? null : () => followLink()),
    );
  }
}

class _InfoLink {
  const _InfoLink(
    this.key,
    this.label,
    this.icon, {
    this.screen,
    this.path,
    this.report = false,
  });

  final String key;
  final String label;
  final IconData icon;

  /// Screen inside the app, for pages people read.
  final SettingsMenuValue? screen;

  /// Static file opened in a new tab, for files agents read.
  final String? path;

  /// The bug report row: a Report button opens the report window.
  final bool report;
}

/// Opens one of the AuTrade info screens inside the app, so the side menu
/// and top bar stay in place.
void openAuTradeInfoScreen(SettingsMenuValue screen) {
  routingState.selectedMenu = MainMenuValue.settings;
  routingState.settingsState.selectedMenu = screen;
}

/// The Help and info group in the side menu. Help, Fees and For AI agents
/// open inside the app; llms.txt is a plain file and opens in a new tab.
/// The static pages /help/, /fees/ and /agents/ stay for agents and
/// crawlers, which cannot read the app's canvas.
class InfoLinks extends StatelessWidget {
  const InfoLinks({super.key});

  static const List<_InfoLink> _links = [
    _InfoLink(
      'info-link-help',
      LocaleKeys.infoLinkHowItWorks,
      UnmirroredIcons.helpOutline,
      screen: SettingsMenuValue.help,
    ),
    _InfoLink(
      'info-link-fees',
      LocaleKeys.infoLinkFees,
      Icons.percent,
      screen: SettingsMenuValue.fees,
    ),
    _InfoLink(
      'info-link-agents',
      LocaleKeys.infoLinkAgents,
      Icons.smart_toy_outlined,
      screen: SettingsMenuValue.agents,
    ),
    _InfoLink(
      'info-link-terms',
      LocaleKeys.settingsMenuTerms,
      Icons.gavel_outlined,
      screen: SettingsMenuValue.terms,
    ),
    _InfoLink(
      'info-link-report',
      LocaleKeys.auiReportTitle,
      Icons.bug_report_outlined,
      report: true,
    ),
    _InfoLink(
      'info-link-llms',
      LocaleKeys.infoLinkLlms,
      Icons.description_outlined,
      path: '/llms.txt',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final ThemeData themeData = Theme.of(context);
    final Color color = theme.custom.mainMenuItemColor;

    return ListenableBuilder(
      listenable: routingState.settingsState,
      builder: (context, _) {
        final onSettings = routingState.selectedMenu == MainMenuValue.settings;
        final current = routingState.settingsState.selectedMenu;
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
            for (final link in _links)
              _InfoLinkItem(
                link: link,
                color: color,
                isSelected:
                    onSettings && link.screen != null && link.screen == current,
              ),
          ],
        );
      },
    );
  }
}

class _InfoLinkItem extends StatelessWidget {
  const _InfoLinkItem({
    required this.link,
    required this.color,
    required this.isSelected,
  });

  final _InfoLink link;
  final Color color;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final ThemeData themeData = Theme.of(context);
    final Color itemColor = isSelected ? themeData.colorScheme.primary : color;
    final TextStyle? textStyle = themeData.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: itemColor,
    );
    final BorderRadius radius = BorderRadius.circular(10);

    Widget row(VoidCallback? onTap) => InkWell(
      key: Key(link.key),
      onTap: onTap,
      customBorder: RoundedRectangleBorder(borderRadius: radius),
      mouseCursor: SystemMouseCursors.click,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
        child: Row(
          children: [
            Icon(link.icon, size: 20, color: itemColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                link.label.tr(),
                style: textStyle,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (link.path != null)
              Icon(
                Icons.open_in_new,
                size: 14,
                color: itemColor.withValues(alpha: 0.6),
              ),
            if (link.report)
              OutlinedButton(
                key: const Key('info-link-report-button'),
                onPressed: () => context.showFeedback(),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
                child: Text(LocaleKeys.auiReportButton.tr()),
              ),
          ],
        ),
      ),
    );

    final String? path = link.path;
    final SettingsMenuValue? screen = link.screen;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: isSelected
            ? themeData.colorScheme.primary.withValues(alpha: 0.12)
            : themeData.colorScheme.onSurface,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: path != null
            ? AuTradePageLink(
                path: path,
                builder: (context, followLink) => row(followLink),
              )
            : link.report
            ? row(() => context.showFeedback())
            : row(screen == null ? null : () => openAuTradeInfoScreen(screen)),
      ),
    );
  }
}
