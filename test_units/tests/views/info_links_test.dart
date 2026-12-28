// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/router/parsers/settings_route_parser.dart';
import 'package:web_dex/router/routes.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';

class _RecordingLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final List<String> launched = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async => true;
}

void testInfoLinks() {
  test('static page addresses are absolute', () {
    for (final path in ['/help/', '/fees/', '/agents/', '/llms.txt']) {
      final uri = autradePageUri(path);
      expect(uri.hasScheme, isTrue, reason: path);
      expect(uri.path, path);
    }
  });

  testWidgets('help, fees and agents open inside the app; llms.txt in a tab', (
    tester,
  ) async {
    final launcher = _RecordingLauncher();
    final previous = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    addTearDown(() {
      routingState.selectedMenu = MainMenuValue.wallet;
      routingState.settingsState.selectedMenu = SettingsMenuValue.none;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: InfoLinks())),
      ),
    );

    const inApp = {
      'info-link-help': SettingsMenuValue.help,
      'info-link-fees': SettingsMenuValue.fees,
      'info-link-agents': SettingsMenuValue.agents,
      'info-link-terms': SettingsMenuValue.terms,
    };
    for (final entry in inApp.entries) {
      await tester.tap(find.byKey(Key(entry.key)));
      await tester.pumpAndSettle();
      expect(routingState.selectedMenu, MainMenuValue.settings);
      expect(routingState.settingsState.selectedMenu, entry.value);
    }
    expect(launcher.launched, isEmpty);

    await tester.tap(find.byKey(const Key('info-link-llms')));
    await tester.pumpAndSettle();
    expect(launcher.launched, hasLength(1));
    expect(Uri.parse(launcher.launched.single).path, '/llms.txt');
    expect(Uri.parse(launcher.launched.single).hasScheme, isTrue);
  });

  test('in-app info screens have their own addresses', () {
    const screens = {
      'help': SettingsMenuValue.help,
      'fees': SettingsMenuValue.fees,
      'agents': SettingsMenuValue.agents,
      'terms': SettingsMenuValue.terms,
    };
    for (final entry in screens.entries) {
      final path = settingsRouteParser.getRoutePath(
        Uri.parse('/settings/${entry.key}'),
      );
      expect(path, isA<SettingsRoutePath>());
      expect((path as SettingsRoutePath).selectedMenu, entry.value);
      expect(path.location, '/settings/${entry.key}');
    }
  });
}

void main() => testInfoLinks();
