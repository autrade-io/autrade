// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';

/// AuTrade gold, the bright gold of aurumcoin.com (its hover colour), used
/// for accents, borders, hover and text on dark backgrounds.
///
/// On white it has a contrast ratio of about 2.4:1, so it is never used for
/// text on light backgrounds.
const Color autradeGold = Color(0xFFC9A227);

/// The deep gold of aurumcoin.com headings and links. On white it has a
/// contrast ratio of about 3.4:1: enough for headings and large text, not
/// for small text.
const Color autradeGoldDeep = Color(0xFF9C8B27);

/// A darker AU gold for small gold text, such as links, on light
/// backgrounds (about 5.3:1 on white, which meets WCAG AA).
const Color autradeGoldText = Color(0xFF7A6C1E);

/// Colour for the main title of a page: gold in the dark theme and the
/// deep aurumcoin.com gold in the light theme.
Color autradeHeadingColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? autradeGold
    : autradeGoldDeep;

/// Colour for small gold text such as links: gold in the dark theme and the
/// darker gold in the light theme, so it stays readable.
Color autradeLinkColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? autradeGold
    : autradeGoldText;

/// AuTrade charcoal, used for regular text and primary buttons.
const Color autradeCharcoal = Color(0xFF1A1D20);

/// The AuTrade.io logo: the gold mark with the "AuTrade.io" wordmark.
///
/// The light variant has charcoal letters for light backgrounds and the dark
/// variant has light letters for dark backgrounds.
class AuTradeLogo extends StatelessWidget {
  const AuTradeLogo({super.key, this.height = 32, this.themeMode});

  /// The height of the logo. Width scales proportionally.
  final double height;

  /// If set, forces the logo to display in the specified theme mode
  /// regardless of the current app theme. Useful for theme previews.
  final ThemeMode? themeMode;

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = themeMode != null
        ? themeMode == ThemeMode.dark
        : Theme.of(context).brightness == Brightness.dark;
    final String variant = isDarkTheme ? 'dark' : 'light';

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Image.asset(
        '$assetsPath/logo/autrade_logo_$variant.png',
        height: height,
        filterQuality: FilterQuality.medium,
        semanticLabel: appShortTitle,
      ),
    );
  }
}
