import 'package:easy_localization/easy_localization.dart';
import 'package:feedback/feedback.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/services/feedback/custom_feedback_form.dart';
import 'package:web_dex/services/feedback/feedback_edge_hit_fix.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';

/// Wraps the app with BetterFeedback in AuTrade's own look: gold and black,
/// the app's fonts, and the app's chosen language (not the browser's), so
/// labels and text direction match the rest of the app.
class AppFeedbackWrapper extends StatelessWidget {
  const AppFeedbackWrapper({super.key, required this.child});

  final Widget child;

  /// The app's fonts, with fallbacks for Hebrew, Arabic and Chinese, so any
  /// text typed in a report shows.
  static const String fontFamily = 'Montserrat';
  static const List<String> fontFamilyFallback = [
    'Heebo',
    'NotoSansArabic',
    'NotoSansSC',
  ];

  /// The pen colours offered on the screenshot.
  static const List<Color> drawColors = [
    Color(0xFFE53935),
    Color(0xFF43A047),
    Color(0xFF1E88E5),
    autradeGold,
  ];

  /// The theme of the report form under the screenshot.
  static ThemeData formTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: autradeGold,
          brightness: brightness,
        ).copyWith(
          primary: dark ? autradeGold : autradeCharcoal,
          onPrimary: dark ? autradeCharcoal : Colors.white,
          secondary: dark ? autradeGold : autradeGoldDeep,
        );
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: dark ? autradeGold : autradeGoldDeep,
            width: 2,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? autradeGold : autradeCharcoal,
          foregroundColor: dark ? autradeCharcoal : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? autradeGold : autradeGoldText,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    // AuTrade: presses at the screen's side edges reach the app again.
    return FeedbackEdgeHitFix(
      child: BetterFeedback(
        feedbackBuilder: (context, onSubmit, scrollController) => Theme(
          data: formTheme(Theme.of(context).brightness),
          child: CustomFeedbackForm.feedbackBuilder(
            context,
            onSubmit,
            scrollController,
          ),
        ),
        // The app's language, not the browser's. Every language the app has
        // is translated in the feedback package; any other falls back to
        // English there.
        localeOverride: EasyLocalization.of(context)?.locale,
        themeMode: ThemeMode.system,
        theme: _buildFeedbackTheme(brightness),
        darkTheme: _buildFeedbackTheme(Brightness.dark),
        child: child,
      ),
    );
  }

  FeedbackThemeData _buildFeedbackTheme(Brightness brightness) {
    final base = brightness == Brightness.light
        ? FeedbackThemeData.light()
        : FeedbackThemeData.dark();
    final dark = brightness == Brightness.dark;
    return FeedbackThemeData(
      background: base.background,
      feedbackSheetColor: base.feedbackSheetColor,
      activeFeedbackModeColor: dark ? autradeGold : autradeGoldDeep,
      drawColors: drawColors,
      bottomSheetDescriptionStyle: base.bottomSheetDescriptionStyle.copyWith(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      bottomSheetTextInputStyle: base.bottomSheetTextInputStyle.copyWith(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      dragHandleColor: base.dragHandleColor,
      colorScheme: formTheme(brightness).colorScheme,
      sheetIsDraggable: true,
      feedbackSheetHeight: 0.45,
    );
  }
}
