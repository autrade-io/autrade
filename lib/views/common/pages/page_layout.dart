import 'package:flutter/material.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/views/common/pages/page_plate.dart';
import 'package:web_dex/views/settings/widgets/security_settings/seed_settings/backup_seed_notification.dart';

class PageLayout extends StatelessWidget {
  const PageLayout({
    required this.content,
    this.header,
    this.noBackground = true,
    this.padding,
    this.scrollsAsPage = false,
  });

  final Widget content;
  final Widget? header;
  final bool noBackground;
  final EdgeInsetsGeometry? padding;

  /// AuTrade: the whole page scrolls as one, with a slim backup banner, so a
  /// tall form (Swap) is not squeezed into a small inner frame. The content
  /// then gets its natural height and must not use Flexible or Expanded.
  final bool scrollsAsPage;

  @override
  Widget build(BuildContext context) {
    if (scrollsAsPage) {
      return SingleChildScrollView(
        key: const Key('page-layout-scroll'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BackupSeedNotification(hideOnMobile: false, compact: true),
            if (header != null) header!,
            PagePlate(
              noBackground: noBackground,
              padding:
                  padding ??
                  (isMobile ? EdgeInsets.zero : PagePlate.standardPadding),
              child: content,
            ),
            const SizedBox(height: 24),
          ],
        ),
      );
    }
    if (isMobile) {
      return _MobileLayout(
        header: header,
        content: content,
        noBackground: noBackground,
        padding: padding ?? EdgeInsets.zero,
      );
    }
    return _DesktopLayout(
      header: header,
      content: content,
      noBackground: noBackground,
      padding: padding ?? PagePlate.standardPadding,
    );
  }
}

class _MobileLayout extends StatelessWidget {
  const _MobileLayout({
    required this.content,
    this.header,
    this.noBackground = false,
    this.padding = PagePlate.standardPadding,
  });

  final Widget? header;
  final Widget content;
  final bool noBackground;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.max,
      children: [
        const BackupSeedNotification(hideOnMobile: false),
        if (header != null) header!,
        Flexible(
          child: PagePlate(
            noBackground: noBackground,
            padding: padding,
            child: Column(mainAxisSize: MainAxisSize.max, children: [content]),
          ),
        ),
      ],
    );
  }
}

class _DesktopLayout extends StatelessWidget {
  const _DesktopLayout({
    required this.content,
    this.header,
    this.noBackground = false,
    this.padding,
  });

  final Widget content;
  final Widget? header;
  final bool noBackground;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const BackupSeedNotification(),
        Flexible(
          child: PagePlate(
            noBackground: noBackground,
            padding: padding ?? EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (header != null) ...[const SizedBox(height: 23), header!],
                content,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
