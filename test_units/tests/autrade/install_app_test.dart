// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/services/install_app/install_app_offer.dart';
import 'package:web_dex/views/common/main_menu/install_app_item.dart';

String _agent(String ua, {String platform = '', int touch = 0}) =>
    jsonEncode({'ua': ua, 'platform': platform, 'touch': touch});

const _cases = <String, (String, String, int, InstallBrowser)>{
  'Android Chrome': (
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'Samsung Internet': (
    'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/26.0 Chrome/122.0.0.0 Mobile Safari/537.36',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'Edge on Android': (
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36 EdgA/131.0.0.0',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'Firefox on Android': (
    'Mozilla/5.0 (Android 14; Mobile; rv:133.0) Gecko/133.0 Firefox/133.0',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'HarmonyOS 4 Huawei Browser': (
    'Mozilla/5.0 (Linux; Android 12; HarmonyOS; NOH-AN00; HMSCore 6.13.0.302) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.5735.196 HuaweiBrowser/15.0.4.312 Mobile Safari/537.36',
    'Linux aarch64',
    5,
    InstallBrowser.android,
  ),
  'HarmonyOS NEXT (ArkWeb)': (
    'Mozilla/5.0 (Phone; OpenHarmony 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36 ArkWeb/4.1.6.1 Mobile HuaweiBrowser/5.0.4.300',
    '',
    5,
    InstallBrowser.other,
  ),
  'HyperOS / MIUI Mi Browser': (
    'Mozilla/5.0 (Linux; U; Android 13; zh-cn; 2210132C Build/TKQ1.221114.001) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/112.0.5615.136 Mobile Safari/537.36 XiaoMi/MiuiBrowser/18.0.30',
    'Linux aarch64',
    5,
    InstallBrowser.android,
  ),
  'UC Browser': (
    'Mozilla/5.0 (Linux; U; Android 12; en-US; V2111 Build/SP1A.210812.003) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/100.0.4896.58 UCBrowser/15.0.0.1312 Mobile Safari/537.36',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'QQ Browser': (
    'Mozilla/5.0 (Linux; U; Android 13; zh-cn; PGT-AN10 Build/HONORPGT-AN10) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/109.0.5414.86 MQQBrowser/14.6 Mobile Safari/537.36',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'Opera on Android': (
    'Mozilla/5.0 (Linux; Android 14; SM-A546B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36 OPR/86.0.0.0',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'Yandex on Android': (
    'Mozilla/5.0 (Linux; Android 13; M2101K6G) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 YaBrowser/24.10.2.98.00 SA/3 Mobile Safari/537.36',
    'Linux armv8l',
    5,
    InstallBrowser.android,
  ),
  'iPhone Safari': (
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
    'iPhone',
    5,
    InstallBrowser.ios,
  ),
  'iPhone Chrome': (
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0.6778.73 Mobile/15E148 Safari/604.1',
    'iPhone',
    5,
    InstallBrowser.ios,
  ),
  'iPhone Firefox': (
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/133.0 Mobile/15E148 Safari/605.1.15',
    'iPhone',
    5,
    InstallBrowser.ios,
  ),
  'iPhone Edge': (
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 EdgiOS/131.0.2903.92 Mobile/15E148 Safari/605.1.15',
    'iPhone',
    5,
    InstallBrowser.ios,
  ),
  'iPad asking for the desktop site': (
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
    'MacIntel',
    5,
    InstallBrowser.ios,
  ),
  'Mac Safari': (
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
    'MacIntel',
    0,
    InstallBrowser.macSafari,
  ),
  'Mac Chrome': (
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'MacIntel',
    0,
    InstallBrowser.chromiumDesktop,
  ),
  'Windows Chrome': (
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Win32',
    0,
    InstallBrowser.chromiumDesktop,
  ),
  'Windows Edge': (
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0',
    'Win32',
    0,
    InstallBrowser.chromiumDesktop,
  ),
  'Linux Chrome': (
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Linux x86_64',
    0,
    InstallBrowser.chromiumDesktop,
  ),
  'Windows Firefox': (
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0',
    'Win32',
    0,
    InstallBrowser.other,
  ),
  'Mac Firefox': (
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:133.0) Gecko/20100101 Firefox/133.0',
    'MacIntel',
    0,
    InstallBrowser.other,
  ),
  'Unknown device': ('SomeTV/1.0', '', 0, InstallBrowser.other),
};

Future<void> _openDialog(WidgetTester tester, InstallOffer offer) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => InstallAppStepsDialog(offer: offer),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void testInstallApp() {
  test('each browser and system is recognised for installing', () {
    for (final entry in _cases.entries) {
      final (ua, platform, touch, expected) = entry.value;
      expect(
        installBrowserFromAgent(_agent(ua, platform: platform, touch: touch)),
        expected,
        reason: entry.key,
      );
    }
  });

  test('a missing or broken browser description gives the general steps', () {
    expect(installBrowserFromAgent(''), InstallBrowser.other);
    expect(installBrowserFromAgent('{}'), InstallBrowser.other);
    expect(installBrowserFromAgent('not json'), InstallBrowser.other);
  });

  test('the item does what fits each case', () {
    for (final b in InstallBrowser.values) {
      expect(
        installOfferFor(standalone: true, promptReady: true, browser: b),
        InstallOffer.none,
        reason: 'installed already: $b',
      );
      expect(
        installOfferFor(standalone: false, promptReady: true, browser: b),
        InstallOffer.prompt,
        reason: 'browser dialog ready: $b',
      );
    }
    const expected = {
      InstallBrowser.ios: InstallOffer.iosSteps,
      InstallBrowser.macSafari: InstallOffer.macSteps,
      InstallBrowser.android: InstallOffer.androidMenuSteps,
      InstallBrowser.chromiumDesktop: InstallOffer.desktopMenuSteps,
      InstallBrowser.other: InstallOffer.genericSteps,
    };
    for (final e in expected.entries) {
      expect(
        installOfferFor(standalone: false, promptReady: false, browser: e.key),
        e.value,
        reason: '${e.key} before the browser dialog is ready',
      );
    }
  });

  test('an installed AuTrade opened in a tab says to open the app', () {
    for (final b in [InstallBrowser.android, InstallBrowser.chromiumDesktop]) {
      expect(
        installOfferFor(
          standalone: false,
          promptReady: false,
          browser: b,
          knownInstalled: true,
        ),
        InstallOffer.alreadyInstalled,
        reason: '$b',
      );
      // Uninstalled again: the browser offers its dialog, which wins.
      expect(
        installOfferFor(
          standalone: false,
          promptReady: true,
          browser: b,
          knownInstalled: true,
        ),
        InstallOffer.prompt,
      );
      // Inside the installed app the item is hidden.
      expect(
        installOfferFor(
          standalone: true,
          promptReady: false,
          browser: b,
          knownInstalled: true,
        ),
        InstallOffer.none,
      );
    }
    // Apple keeps the installed app's storage apart, so no mark is seen
    // there; other browsers keep their steps.
    for (final e in {
      InstallBrowser.ios: InstallOffer.iosSteps,
      InstallBrowser.macSafari: InstallOffer.macSteps,
      InstallBrowser.other: InstallOffer.genericSteps,
    }.entries) {
      expect(
        installOfferFor(
          standalone: false,
          promptReady: false,
          browser: e.key,
          knownInstalled: true,
        ),
        e.value,
      );
    }
  });

  testWidgets('already installed: open the app, with the backup line', (
    tester,
  ) async {
    await _openDialog(tester, InstallOffer.alreadyInstalled);
    expect(
      find.byKey(const Key('install-app-dialog-alreadyInstalled')),
      findsOneWidget,
    );
    expect(find.text('auiInstallAlreadyTitle'), findsOneWidget);
    expect(find.text('auiInstallAlreadyBody'), findsOneWidget);
    expect(find.byKey(const Key('install-app-delete-warning')), findsOne);
    expect(find.text('auiInstallMenuRetry'), findsNothing);
  });

  test('the browser can find the installed app from the manifest', () {
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync())
            as Map<String, dynamic>;
    // false keeps the browser offering to install this site itself.
    expect(manifest['prefer_related_applications'], isFalse);
    final apps = (manifest['related_applications'] as List)
        .cast<Map<String, dynamic>>()
        .where((a) => a['platform'] == 'webapp')
        .toList();
    expect(apps, hasLength(1));
    expect(apps.single['url'], '/manifest.json');
    expect(apps.single['id'], isNotNull);
    final js = File(
      'web/services/install_app/install_app.js',
    ).readAsStringSync();
    expect(js.contains('getInstalledRelatedApps'), isTrue);
    expect(js.contains('askBrowser();'), isTrue);
    // A "no" must not clear the mark: older browsers always say no.
    final ask = js.substring(
      js.indexOf('function askBrowser'),
      js.indexOf('askBrowser();'),
    );
    expect(ask.contains('mark(INSTALLED_KEY, false)'), isFalse);
    expect(ask.contains('mark(INSTALLED_KEY, true)'), isTrue);
  });

  test('the install mark is cleared when the browser offers to install', () {
    final js = File(
      'web/services/install_app/install_app.js',
    ).readAsStringSync();
    final offer = js.indexOf('"beforeinstallprompt"');
    final installed = js.indexOf('"appinstalled"');
    expect(js.indexOf('mark(INSTALLED_KEY, false)', offer), greaterThan(0));
    expect(
      js.indexOf('mark(INSTALLED_KEY, false)', offer),
      lessThan(installed),
    );
    expect(js.indexOf('mark(INSTALLED_KEY, true)', installed), greaterThan(0));
  });

  testWidgets('iPhone steps warn that the wallet must be restored', (
    tester,
  ) async {
    await _openDialog(tester, InstallOffer.iosSteps);
    expect(find.byKey(const Key('install-app-dialog-iosSteps')), findsOne);
    expect(find.byKey(const Key('install-app-delete-warning')), findsNothing);
    expect(find.byKey(const Key('install-app-warning')), findsOneWidget);
    expect(find.text('auiInstallIosWarn'), findsOneWidget);
    expect(find.text('auiInstallIosAlt'), findsOneWidget);
  });

  testWidgets('Mac Safari steps warn that the wallet must be restored', (
    tester,
  ) async {
    await _openDialog(tester, InstallOffer.macSteps);
    expect(find.byKey(const Key('install-app-warning')), findsOneWidget);
    expect(find.text('auiInstallMacWarn'), findsOneWidget);
  });

  testWidgets('menu steps on Android and computers need no wallet warning', (
    tester,
  ) async {
    for (final offer in [
      InstallOffer.androidMenuSteps,
      InstallOffer.desktopMenuSteps,
    ]) {
      await _openDialog(tester, offer);
      expect(find.byKey(const Key('install-app-warning')), findsNothing);
      expect(find.text('auiInstallMenuRetry'), findsOneWidget);
      expect(find.text('auiInstallWorksAnyway'), findsOneWidget);
      expect(
        find.byKey(const Key('install-app-delete-warning')),
        findsOneWidget,
      );
      expect(find.text('auiInstallDeleteWarn'), findsOneWidget);
      expect(find.byKey(const Key('install-app-already-hint')), findsOne);
      await tester.tap(find.text('auiInstallIosOk'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('any other browser gets general steps and works without them', (
    tester,
  ) async {
    await _openDialog(tester, InstallOffer.genericSteps);
    expect(find.text('auiInstallGenericSteps'), findsOneWidget);
    expect(find.byKey(const Key('install-app-works-anyway')), findsOneWidget);
  });

  test('every install text is in all 8 languages', () {
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    final keys = en.keys.where((k) => k.startsWith('auiInstall')).toList();
    expect(keys.length, 24);
    for (final lang in ['es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final m =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final k in keys) {
        expect((m[k] as String?)?.trim(), isNotEmpty, reason: '$lang $k');
      }
    }
    for (final lang in ['en', 'he', 'ar']) {
      final m =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      // The warning names the recovery phrase's 12 words.
      expect((m['auiInstallIosWarn'] as String).contains('12'), isTrue);
      expect((m['auiInstallMacWarn'] as String).contains('12'), isTrue);
    }
  });

  test('the note after an install shows once, only where data is shared', () {
    bool show({
      bool installedNow = false,
      bool standalone = false,
      bool noteSeen = false,
      bool alreadyShown = false,
      InstallBrowser browser = InstallBrowser.android,
    }) => shouldShowInstallNote(
      installedNow: installedNow,
      standalone: standalone,
      noteSeen: noteSeen,
      alreadyShown: alreadyShown,
      browser: browser,
    );

    // Right after the browser installs the site, even if seen before.
    expect(show(installedNow: true), isTrue);
    expect(show(installedNow: true, noteSeen: true), isTrue);
    expect(
      show(installedNow: true, browser: InstallBrowser.chromiumDesktop),
      isTrue,
    );
    // First start of the installed app on a device that has not seen it.
    expect(show(standalone: true), isTrue);
    expect(show(standalone: true, noteSeen: true), isFalse);
    // Never twice on one page, and never in an ordinary browser tab.
    expect(show(installedNow: true, alreadyShown: true), isFalse);
    expect(show(), isFalse);
    // iPhone, iPad and Mac Safari have their own warning.
    for (final b in [InstallBrowser.ios, InstallBrowser.macSafari]) {
      expect(show(installedNow: true, browser: b), isFalse);
      expect(show(standalone: true, browser: b), isFalse);
    }
  });

  testWidgets('the note after an install shows the backup line', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: InstallAppDoneDialog())),
    );
    expect(find.byKey(const Key('install-app-done-dialog')), findsOneWidget);
    expect(find.text('auiInstallDoneTitle'), findsOneWidget);
    expect(find.text('auiInstallDeleteWarn'), findsOneWidget);
    expect(find.text('auiInstallIosOk'), findsOneWidget);
  });

  test('outside a browser the note is never forced on', () {
    final src = File(
      'lib/services/install_app/install_app_bridge_stub.dart',
    ).readAsStringSync();
    expect(src.contains('bool get noteSeen => true;'), isTrue);
    expect(src.contains('bool takeInstalled() => false;'), isTrue);
    final web = File(
      'lib/services/install_app/install_app_bridge_web.dart',
    ).readAsStringSync();
    expect(web.contains('return true;'), isTrue);
  });

  test('the delete warning points to Settings > Security in each language', () {
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final m =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      final warn = m['auiInstallDeleteWarn'] as String;
      expect(warn.contains(m['settings'] as String), isTrue, reason: lang);
      expect(
        warn.contains(m['settingsMenuSecurity'] as String),
        isTrue,
        reason: lang,
      );
    }
  });

  test('the site can be installed: manifest, icons and the install script', () {
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(manifest['name'], 'AuTrade');
    expect(manifest['display'], 'standalone');
    expect(manifest['start_url'], isNotNull);
    final sizes = (manifest['icons'] as List)
        .map((i) => (i as Map)['sizes'])
        .toSet();
    expect(sizes.containsAll({'192x192', '512x512'}), isTrue);
    for (final i in manifest['icons'] as List) {
      final src = ((i as Map)['src'] as String).replaceFirst('/', '');
      expect(File('web/$src').existsSync(), isTrue, reason: src);
    }
    final index = File('web/index.html').readAsStringSync();
    final script = index.indexOf('/services/install_app/install_app.js');
    expect(script, greaterThan(0));
    expect(
      script,
      lessThan(index.indexOf('flutter_bootstrap.js')),
      reason: 'the install event must be caught before the app loads',
    );
    final js = File(
      'web/services/install_app/install_app.js',
    ).readAsStringSync();
    for (final name in [
      'beforeinstallprompt',
      'appinstalled',
      'autradeInstallReady',
      'autradeInstallStandalone',
      'autradeInstallAgent',
      'autradeInstallRun',
      'autradeInstallTakeInstalled',
      'autradeInstallKnown',
      'autradeInstallNoteSeen',
      'autradeInstallMarkNoteSeen',
    ]) {
      expect(js.contains(name), isTrue, reason: name);
    }
  });

  test('the install item sits under Buy / Sell in both menus', () {
    final desktop = File(
      'lib/views/common/main_menu/main_menu_desktop.dart',
    ).readAsStringSync();
    expect(
      desktop.indexOf('InstallAppDesktopItem()'),
      greaterThan(desktop.indexOf("Key('main-menu-fiat')")),
    );
    final mobile = File(
      'lib/views/common/main_menu/main_menu_bar_mobile.dart',
    ).readAsStringSync();
    expect(
      mobile.indexOf('InstallAppMobileItem()'),
      greaterThan(mobile.indexOf('MainMenuValue.fiat,')),
    );
    expect(mobile.contains('installOffer != InstallOffer.none'), isTrue);
  });
}
