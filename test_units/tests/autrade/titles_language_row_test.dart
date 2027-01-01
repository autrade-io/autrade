// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Dec 30 (1230b): the Buy / Sell page and Settings > General use the gold
// title of How it works, and on a phone Settings has its own "Choose
// language" row right under General.
import 'dart:convert';
import 'dart:io';

import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/bloc/version_info/version_info_bloc.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/views/coming_soon/coming_soon_page.dart';
import 'package:web_dex/views/main_layout/widgets/language_picker.dart';
import 'package:web_dex/views/settings/widgets/settings_menu/settings_menu.dart';

const _langs = ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he'];

/// One text from a translation file.
String _text(String lang, String key) =>
    (jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
            as Map<String, dynamic>)[key]
        as String;

/// Loads the app's real translation files from disk.
class _FileAssetLoader extends AssetLoader {
  const _FileAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(
            File('assets/translations/${locale.languageCode}.json')
                .readAsStringSync(),
          )
          as Map<String, dynamic>;
}

class _FakeAuthBloc extends Cubit<AuthBlocState> implements AuthBloc {
  _FakeAuthBloc() : super(AuthBlocState.initial());

  @override
  void add(AuthBlocEvent event) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVersionBloc extends Cubit<VersionInfoState>
    implements VersionInfoBloc {
  _FakeVersionBloc() : super(const VersionInfoInitial());

  @override
  void add(VersionInfoEvent event) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pumps [child] in a phone-sized app with the real texts for [lang].
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  String lang = 'en',
  Size size = const Size(390, 1400),
  ThemeData? themeData,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = _FakeAuthBloc();
  final version = _FakeVersionBloc();
  addTearDown(auth.close);
  addTearDown(version.close);
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: [for (final l in _langs) Locale(l)],
      fallbackLocale: const Locale('en'),
      startLocale: Locale(lang),
      saveLocale: false,
      path: 'assets/translations',
      assetLoader: const _FileAssetLoader(),
      child: Builder(
        builder: (context) => MaterialApp(
          theme: themeData,
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          home: MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: auth),
              BlocProvider<VersionInfoBloc>.value(value: version),
            ],
            child: Scaffold(body: child),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The tests; run from test_units/main.dart.
void testTitlesAndLanguageRow() {

  test('"Choose language" exists in all 8 languages', () {
    for (final lang in _langs) {
      final map =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      final text = map['auiChooseLanguage'] as String?;
      expect(text?.trim(), isNotEmpty, reason: lang);
    }
    // The Hebrew wording asked for ("choose language"), kept as escapes so the
    // code holds no Hebrew letters.
    expect(
      _text('he', 'auiChooseLanguage'),
      '\u05d1\u05d7\u05e8 \u05e9\u05e4\u05d4',
    );
  });

  testWidgets('Buy / Sell: the title is the gold title bar', (tester) async {
    await _pump(
      tester,
      const ComingSoonPage(title: 'Buy / Sell', explainFiat: true),
    );
    final bar = find.byKey(const Key('au-title-bar'));
    expect(bar, findsOneWidget);
    expect(
      find.descendant(of: bar, matching: find.text('Buy / Sell')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('fiat-explanation')), findsOneWidget);
  });

  // Jan 1: the "coming soon" word under the gold Buy / Sell title is plain
  // text colour (dark on light, light on dark), not a second gold line.
  for (final dark in [false, true]) {
    testWidgets('Buy / Sell: "coming soon" is plain text colour '
        '(${dark ? 'dark' : 'light'} mode)', (tester) async {
      final t = dark ? theme.global.dark : theme.global.light;
      await _pump(
        tester,
        const ComingSoonPage(title: 'Buy / Sell', explainFiat: true),
        themeData: t,
      );
      final label = tester.widget<Text>(
        find.byKey(const Key('coming-soon-label')),
      );
      final color = label.style?.color;
      expect(color, t.textTheme.bodyMedium!.color);
      expect(color, isNot(const Color(0xFFC9A227)));
      // Dark text on the light page, light text on the dark page.
      expect(color!.computeLuminance() < 0.5, !dark);
    });
  }

  testWidgets('a coming-soon page without a title has no title bar', (
    tester,
  ) async {
    await _pump(tester, const ComingSoonPage());
    expect(find.byKey(const Key('au-title-bar')), findsNothing);
  });

  for (final lang in ['en', 'he']) {
    testWidgets('phone Settings ($lang): "Choose language" sits right under '
        'General and shows the current language', (tester) async {
      await _pump(
        tester,
        SettingsMenu(
          selectedMenu: SettingsMenuValue.none,
          onMenuSelect: (_) {},
        ),
        lang: lang,
      );
      final general = find.byKey(const Key('settings-menu-item-general'));
      final language = find.byKey(const Key('settings-menu-item-language'));
      final privacy = find.byKey(const Key('settings-menu-item-privacy'));
      expect(general, findsOneWidget);
      expect(language, findsOneWidget);
      final yGeneral = tester.getTopLeft(general).dy;
      final yLanguage = tester.getTopLeft(language).dy;
      final yPrivacy = tester.getTopLeft(privacy).dy;
      expect(yLanguage, greaterThan(yGeneral));
      expect(yLanguage, lessThan(yPrivacy));
      expect(
        find.descendant(
          of: language,
          matching: find.text(_text(lang, 'auiChooseLanguage')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: language,
          matching: find.text(languageNativeName(lang)),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('phone Settings: the row opens the language menu', (
    tester,
  ) async {
    await _pump(
      tester,
      SettingsMenu(selectedMenu: SettingsMenuValue.none, onMenuSelect: (_) {}),
    );
    await tester.tap(find.byKey(const Key('settings-menu-item-language')));
    await tester.pumpAndSettle();
    // The same menu as the picker in General: every language by its own name.
    expect(find.text(languageNativeName('he')), findsWidgets);
    expect(find.text(languageNativeName('de')), findsWidgets);
  });
}
