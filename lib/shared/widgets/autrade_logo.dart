import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';

/// AuTrade gold, used for the logo, accents and large headings only.
///
/// Gold on white has a contrast ratio of about 2.6:1, so it is not used for
/// regular text on light backgrounds.
const Color autradeGold = Color(0xFFC59B27);

/// A deeper AuTrade gold for headings on light backgrounds, where the
/// regular gold is too pale to read comfortably.
const Color autradeGoldDeep = Color(0xFFA67F1C);

/// Colour for the main title of a page: gold in the dark theme and the
/// deeper gold in the light theme.
Color autradeHeadingColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? autradeGold
    : autradeGoldDeep;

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
