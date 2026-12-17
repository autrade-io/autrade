import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';

/// Native names for every language AuTrade can show.
///
/// A language appears in the picker only when it is also listed in
/// [localeList] and has a translation file in assets/translations.
const Map<String, String> kLanguageNativeNames = {
  'en': 'English',
  'he': 'עברית',
};

/// Lets the user choose the app language. The choice is saved on the device
/// by easy_localization. Right-to-left languages such as Hebrew switch the
/// whole layout to right-to-left automatically.
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final current = context.locale.languageCode;
    return PopupMenuButton<Locale>(
      tooltip: '',
      initialValue: context.locale,
      onSelected: (locale) => context.setLocale(locale),
      itemBuilder: (context) => [
        for (final locale in localeList)
          PopupMenuItem<Locale>(
            value: locale,
            child: Text(
              kLanguageNativeNames[locale.languageCode] ??
                  locale.languageCode,
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.language, size: 20),
            const SizedBox(width: 6),
            Text(kLanguageNativeNames[current] ?? current),
          ],
        ),
      ),
    );
  }
}
