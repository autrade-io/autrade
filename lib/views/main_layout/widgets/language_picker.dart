// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/utils/translation_loader.dart';

/// Native names for every language AuTrade can show.
///
/// A language appears in the picker only when it is also listed in
/// [localeList] and has a translation file in assets/translations.
const Map<String, String> kLanguageNativeNames = {
  'en': 'English',
  'es': 'Español',
  'fr': 'Français',
  'de': 'Deutsch',
  'ru': 'Русский',
  'zh': '简体中文',
  'ar': 'العربية',
  'he': '\u05e2\u05d1\u05e8\u05d9\u05ea', // Hebrew
};

/// The language's own name for [code] (such as "Deutsch"), or the code itself.
String languageNativeName(String code) => kLanguageNativeNames[code] ?? code;

/// Opens a menu of the available languages and applies the choice.
///
/// The choice is saved on the device. Right-to-left languages switch the
/// whole layout to right-to-left automatically.
Future<void> showLanguageMenu(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null) return;
  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  final position = RelativeRect.fromRect(
    topLeft & box.size,
    Offset.zero & overlay.size,
  );
  final current = context.locale;
  final selected = await showMenu<Locale>(
    context: context,
    position: position,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    items: [
      for (final locale in localeList)
        CheckedPopupMenuItem<Locale>(
          value: locale,
          checked: locale.languageCode == current.languageCode,
          child: Text(languageNativeName(locale.languageCode)),
        ),
    ],
  );
  if (selected == null || !context.mounted) return;
  if (selected.languageCode == current.languageCode) return;
  // Check that the language file can be read before switching, so a failed
  // download keeps the current language instead of breaking the app.
  final translations = await SafeTranslationLoader.tryRead(
    '$assetsPath/translations',
    selected.languageCode,
  );
  if (!context.mounted) return;
  if (translations == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(LocaleKeys.auiLanguageLoadFailed.tr())),
    );
    return;
  }
  await context.setLocale(selected);
}

/// A pill-shaped language button that matches the theme switcher below it.
class SideMenuLanguagePicker extends StatefulWidget {
  const SideMenuLanguagePicker({
    required this.textColor,
    required this.thumbBgColor,
    required this.backgroundColor,
    super.key,
  });

  final Color textColor;
  final Color thumbBgColor;
  final Color backgroundColor;

  @override
  State<SideMenuLanguagePicker> createState() => _SideMenuLanguagePickerState();
}

/// Tracks the mouse, to show the hover look.
class _SideMenuLanguagePickerState extends State<SideMenuLanguagePicker> {
  /// Corner radius of the picker.
  static const _radius = BorderRadius.all(Radius.circular(20));
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final name = languageNativeName(context.locale.languageCode);
    return Builder(
      builder: (buttonContext) => InkWell(
        key: const Key('language-picker'),
        borderRadius: _radius,
        hoverColor: Colors.transparent,
        onHover: (value) => setState(() => _hovered = value),
        onTap: () => showLanguageMenu(buttonContext),
        child: Container(
          width: 208,
          height: 56,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: _radius,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: widget.thumbBgColor.withValues(
                    alpha: _hovered ? 0.6 : 1,
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(Icons.language, color: widget.textColor, size: 24),
              ),
              Expanded(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.expand_more, color: widget.textColor, size: 20),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings row for small screens, where there is no side menu.
class SettingsLanguagePicker extends StatelessWidget {
  const SettingsLanguagePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Builder(
      builder: (rowContext) => ListTile(
        key: const Key('settings-language-picker'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.language),
        title: Text(languageNativeName(context.locale.languageCode)),
        trailing: Icon(Icons.expand_more, color: theme.iconTheme.color),
        onTap: () => showLanguageMenu(rowContext),
      ),
    );
  }
}
