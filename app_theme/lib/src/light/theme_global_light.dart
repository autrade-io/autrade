import 'package:flutter/material.dart';
import 'theme_custom_light.dart';

ThemeData get themeGlobalLight {
  const Color inputBackgroundColor = Color.fromRGBO(243, 245, 246, 1);
  const Color textColor = Color.fromRGBO(58, 61, 66, 1);

  OutlineInputBorder outlineBorderLight(Color lightAccentColor) =>
      OutlineInputBorder(
        borderSide: BorderSide(color: lightAccentColor),
        borderRadius: BorderRadius.circular(12),
      );

  final ColorScheme colorScheme = const ColorScheme.light().copyWith(
    primary: const Color(0xFF1A1D20), // AuTrade brand color
    onPrimary: const Color(0xFFFFFFFF),
    inversePrimary: const Color(0xFFC9A227), // Lighter purple for gradients
    secondary: const Color(0xFF666666), // Muted gray for accents
    tertiary: const Color.fromARGB(255, 247, 241, 225), // AuTrade cream
    // ColorScheme.light() would keep Material's purple for these.
    primaryContainer: const Color(0xFFF7F1E1),
    onPrimaryContainer: const Color(0xFF1A1D20),
    secondaryContainer: const Color(0xFFEAE3CF),
    onSecondaryContainer: const Color(0xFF1A1D20),
    tertiaryContainer: const Color(0xFFF7F1E1),
    onTertiaryContainer: const Color(0xFF1A1D20),
    surfaceTint: const Color(0xFFC9A227),
    surface: const Color.fromRGBO(255, 255, 255, 1),
    onSurface: const Color.fromRGBO(251, 251, 251, 1),
    error: const Color.fromRGBO(229, 33, 103, 1),
  );

  final TextTheme textTheme = TextTheme(
    headlineMedium: const TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: textColor,
    ),
    headlineSmall: const TextStyle(
      fontSize: 40,
      fontWeight: FontWeight.w700,
      color: textColor,
    ),
    titleLarge: const TextStyle(
      fontSize: 26.0,
      color: textColor,
      fontWeight: FontWeight.w700,
    ),
    titleSmall: const TextStyle(fontSize: 18.0, color: textColor),
    bodyMedium: const TextStyle(
      fontSize: 16.0,
      color: textColor,
      fontWeight: FontWeight.w300,
    ),
    labelLarge: const TextStyle(fontSize: 16.0, color: textColor),
    bodyLarge: TextStyle(
      fontSize: 14.0,
      color: textColor.withAlpha(128),
    ), // 0.5 * 255
    bodySmall: TextStyle(
      fontSize: 12.0,
      color: textColor.withAlpha(204), // 0.8 * 255
      fontWeight: FontWeight.w400,
    ),
  );

  // AuTrade toast: charcoal with a gold edge in both modes, and the app's
  // fonts with fallbacks so Hebrew, Arabic and Chinese render.
  SnackBarThemeData snackBarThemeLight() => const SnackBarThemeData(
    elevation: 12.0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      side: BorderSide(color: Color(0xFFC9A227)),
    ),
    behavior: SnackBarBehavior.floating,
    backgroundColor: Color(0xFF1A1D20),
    contentTextStyle: TextStyle(
      fontFamily: 'Montserrat',
      fontFamilyFallback: ['Heebo', 'NotoSansArabic', 'NotoSansSC'],
      fontSize: 14.0,
      fontWeight: FontWeight.w500,
      color: Color(0xFFF7F1E1),
    ),
    actionTextColor: Color(0xFFE5C35A),
    showCloseIcon: true,
    closeIconColor: Color(0xB3F7F1E1),
  );

  final customTheme = ThemeCustomLight();
  final theme = ThemeData(
    useMaterial3: false,
    fontFamily: 'Montserrat',
    fontFamilyFallback: const ['Heebo', 'NotoSansArabic', 'NotoSansSC'],
    scaffoldBackgroundColor: colorScheme.onSurface,
    cardColor: colorScheme.surface,
    // AuTrade: cards have rounder corners, a thin gold edge and a soft
    // shadow, instead of the flat template cards.
    cardTheme: CardThemeData(
      color: colorScheme.surface,
      elevation: 2,
      shadowColor: const Color(0x1A000000),
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Color(0x409C8B27)),
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
    colorScheme: colorScheme,
    primaryColor: colorScheme.primary,
    dividerColor: const Color.fromRGBO(229, 225, 214, 1),
    appBarTheme: AppBarTheme(color: colorScheme.surface),
    iconTheme: IconThemeData(color: colorScheme.primary),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colorScheme.primary,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Color.fromRGBO(255, 255, 255, 1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
    canvasColor: colorScheme.surface,
    hintColor: const Color.fromRGBO(183, 187, 191, 1),
    snackBarTheme: snackBarThemeLight(),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: const Color(0xFF1A1D20), // AuTrade brand color
      selectionColor: const Color(0xFF1A1D20).withAlpha(77), // 0.3 * 255
      selectionHandleColor: const Color(0xFF1A1D20), // AuTrade brand color
    ),
    inputDecorationTheme: InputDecorationTheme(
      enabledBorder: outlineBorderLight(Colors.transparent),
      disabledBorder: outlineBorderLight(Colors.transparent),
      border: outlineBorderLight(Colors.transparent),
      focusedBorder: outlineBorderLight(Colors.transparent),
      errorBorder: outlineBorderLight(colorScheme.error),
      fillColor: inputBackgroundColor,
      focusColor: inputBackgroundColor,
      hoverColor: Colors.transparent,
      errorStyle: TextStyle(color: colorScheme.error),
      filled: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 22),
      hintStyle: TextStyle(
        color: textColor.withAlpha(148), // 0.58 * 255
      ),
      labelStyle: TextStyle(
        color: textColor.withAlpha(148), // 0.58 * 255
      ),
      prefixIconColor: textColor.withAlpha(148), // 0.58 * 255
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.disabled)) return Colors.grey;
          return colorScheme.primary;
        }),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      checkColor: WidgetStateProperty.all<Color>(Colors.white),
      fillColor: WidgetStateProperty.all<Color>(colorScheme.primary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colorScheme.primary,
    ),
    textTheme: textTheme,
    // AuTrade: scrollbars are always shown, thin and in AuTrade gold, so it
    // is clear when a page or panel has more below.
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: WidgetStateProperty.all<bool>(true),
      thickness: WidgetStateProperty.all<double>(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStateProperty.all<Color?>(const Color(0xCCC9A227)),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      // remove icons shift
      type: BottomNavigationBarType.fixed,
      backgroundColor: colorScheme.surface,
      selectedItemColor: const Color(0xFF1A1D20), // AuTrade brand color
      unselectedItemColor: textColor,
      unselectedLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      selectedLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary.withOpacity(0.5);
          }
          return const Color(0xFFD1D1D1);
        },
      ),
      thumbColor: WidgetStateProperty.resolveWith<Color?>(
        (Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primary;
          }
          return Colors.white;
        },
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: const Color.fromRGBO(243, 245, 246, 1),
        surfaceTintColor: Colors.transparent,
        selectedBackgroundColor: colorScheme.primary,
        foregroundColor: textColor.withAlpha(179), // 0.7 * 255
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: Color.fromRGBO(229, 225, 214, 1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      ),
    ),
    // AuTrade: a thick gold underline under the selected tab, bold label.
    tabBarTheme: TabBarThemeData(
      labelColor: textColor,
      unselectedLabelColor: textColor.withAlpha(150),
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
      dividerColor: Colors.transparent,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(width: 3.0, color: Color(0xFF9C8B27)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
        insets: EdgeInsets.symmetric(horizontal: 12),
      ),
    ),
    extensions: [customTheme],
  );

  // Initialize theme-dependent colors after theme creation
  customTheme.initializeThemeDependentColors(theme);

  return theme;
}
