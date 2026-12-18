import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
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

  testWidgets('each info link opens its page', (tester) async {
    final launcher = _RecordingLauncher();
    final previous = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: InfoLinks())),
      ),
    );

    const expected = {
      'info-link-help': '/help/',
      'info-link-fees': '/fees/',
      'info-link-agents': '/agents/',
      'info-link-llms': '/llms.txt',
    };
    for (final entry in expected.entries) {
      await tester.tap(find.byKey(Key(entry.key)));
      await tester.pumpAndSettle();
      expect(Uri.parse(launcher.launched.last).path, entry.value);
      expect(Uri.parse(launcher.launched.last).hasScheme, isTrue);
    }
    expect(launcher.launched, hasLength(4));
  });
}

void main() => testInfoLinks();
