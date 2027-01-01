// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_dex/services/official_build/official_build.dart';
import 'package:web_dex/views/settings/widgets/general_settings/official_build_line.dart';

void testOfficialBuild() {
  group('Official build', () {
    const commit = '97d20f3f0123456789abcdef0123456789abcdef';
    const listed = {commit};

    test('autrade.io with a listed commit is official', () {
      for (final h in ['autrade.io', 'www.autrade.io', 'AuTrade.io']) {
        expect(
          officialBuildStatus(host: h, commit: commit, listed: listed),
          OfficialBuildStatus.official,
          reason: h,
        );
      }
      // A short commit matches the full one, both ways.
      expect(
        officialBuildStatus(
          host: 'autrade.io',
          commit: '97d20f3f',
          listed: listed,
        ),
        OfficialBuildStatus.official,
      );
      expect(
        officialBuildStatus(
          host: 'autrade.io',
          commit: commit,
          listed: {'97d20f3f'},
        ),
        OfficialBuildStatus.official,
      );
    });

    test('any other site is a copy, whatever the commit', () {
      for (final h in [
        'autrade-io.com',
        'autrade.io.evil.net',
        'evil.com',
        'xautrade.io',
      ]) {
        expect(
          officialBuildStatus(host: h, commit: commit, listed: listed),
          OfficialBuildStatus.copy,
          reason: h,
        );
      }
    });

    test('the test site and a local preview say so', () {
      for (final h in [
        'test.autrade.io',
        'localhost',
        'x.autrade-test.pages.dev',
      ]) {
        expect(
          officialBuildStatus(host: h, commit: commit, listed: null),
          OfficialBuildStatus.testSite,
          reason: h,
        );
      }
    });

    test('an unlisted commit, an unreadable list, or no commit', () {
      expect(
        officialBuildStatus(
          host: 'autrade.io',
          commit: 'abcdef12',
          listed: listed,
        ),
        OfficialBuildStatus.unlisted,
      );
      expect(
        officialBuildStatus(host: 'autrade.io', commit: commit, listed: null),
        OfficialBuildStatus.unknown,
      );
      expect(
        officialBuildStatus(host: 'autrade.io', commit: null, listed: listed),
        OfficialBuildStatus.unknown,
      );
      expect(
        officialBuildStatus(host: 'autrade.io', commit: '97d', listed: listed),
        OfficialBuildStatus.unknown,
      );
      // A native app checks the list only.
      expect(
        officialBuildStatus(host: null, commit: commit, listed: listed),
        OfficialBuildStatus.official,
      );
    });

    test('the list keeps only hex commits', () {
      final s = parseReleases(
        '{"releases":[{"commit":"97D20F3F"},{"commit":"zz"},{"x":1},"a",'
        '{"commit":"abc"}]}',
      );
      expect(s, {'97d20f3f'});
      expect(parseReleases('{"other":[]}'), isEmpty);
    });

    // Jan 1: release names carry the year from 2027 (2027-0101b), so a
    // January name sorts before December's as plain text. The check goes by
    // commit only, so the names and their order never matter.
    test('names with or without the year, in any order, match by commit', () {
      const dec = '7c7b466dd6617249a5d01785f8f0756948c7cef7';
      const jan = '02f6b48baae51552845f86293c78a3fdd66050b3';
      for (final body in [
        '{"releases":[{"commit":"$dec","version":"1231d"},'
            '{"commit":"$jan","version":"2027-0101b"}]}',
        '{"releases":[{"commit":"$jan","version":"2027-0101b"},'
            '{"commit":"$dec","version":"1231d"}]}',
      ]) {
        final l = parseReleases(body);
        expect(l, {dec, jan});
        for (final c in [dec, jan]) {
          expect(
            officialBuildStatus(host: 'autrade.io', commit: c, listed: l),
            OfficialBuildStatus.official,
          );
        }
      }
    });

    test(
      'the list is read from autrade.io only, and failures give null',
      () async {
        Uri? asked;
        final ok = MockClient((req) async {
          asked = req.url;
          return http.Response('{"releases":[{"commit":"$commit"}]}', 200);
        });
        expect(await fetchOfficialReleases(client: ok), listed);
        expect(asked.toString(), 'https://autrade.io/releases.json');
        expect(autradeReleasesUrl, 'https://autrade.io/releases.json');
        final bad = MockClient((_) async => http.Response('no', 404));
        expect(await fetchOfficialReleases(client: bad), isNull);
        final broken = MockClient(
          (_) async => throw const SocketException('x'),
        );
        expect(await fetchOfficialReleases(client: broken), isNull);
        final junk = MockClient((_) async => http.Response('{', 200));
        expect(await fetchOfficialReleases(client: junk), isNull);
      },
    );

    Future<void> pump(WidgetTester t, String? host, Set<String>? list) =>
        t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OfficialBuildLine(
                key: ValueKey(host),
                commit: commit,
                host: host,
                fetch: () async => list,
              ),
            ),
          ),
        );

    testWidgets('the line shows each status', (t) async {
      await pump(t, 'autrade.io', listed);
      await t.pump();
      expect(find.byKey(const Key('official-build-official')), findsOneWidget);
      await pump(t, 'evil.com', listed);
      await t.pump();
      expect(find.byKey(const Key('official-build-copy')), findsOneWidget);
    });

    testWidgets('a copy does not ask autrade.io', (t) async {
      var asked = 0;
      await t.pumpWidget(
        MaterialApp(
          home: OfficialBuildLine(
            commit: commit,
            host: 'evil.com',
            fetch: () async {
              asked++;
              return listed;
            },
          ),
        ),
      );
      await t.pump();
      expect(asked, 0);
      expect(find.byKey(const Key('official-build-copy')), findsOneWidget);
    });

    test('every file AuTrade contributors wrote points to NOTICE', () {
      const line =
          'Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision '
          'and license terms.';
      final dirs = [
        'lib/services/au_discount',
        'lib/services/au_hold',
        'lib/services/official_build',
        'lib/services/install_app',
        'lib/model/autrade',
        'lib/views/autrade_info',
        'test_units/tests/autrade',
        'tools/au-relay/src',
        'tools/au-sale/src',
        'tools/autrade-mcp/src',
        'tools/au-report/src',
        'tools/au-report-worker/src',
      ];
      var count = 0;
      for (final d in dirs) {
        for (final f in Directory(
          d,
        ).listSync(recursive: true).whereType<File>()) {
          if (!RegExp(r'\.(dart|js|mjs|py|sh)$').hasMatch(f.path)) continue;
          final head = f.readAsLinesSync().take(3).join('\n');
          expect(head, contains(line), reason: f.path);
          count++;
        }
      }
      expect(count, greaterThan(50));
      final terms = File('ADDITIONAL-TERMS').readAsStringSync();
      expect(terms, contains('points'));
      expect(File('CONTRIBUTING.md').readAsStringSync(), contains(line));
    });

    test('the repo has the names, security and contributing files', () {
      for (final f in ['TRADEMARKS.md', 'SECURITY.md', 'CONTRIBUTING.md']) {
        final text = File(f).readAsStringSync();
        expect(text, contains('https://autrade.io'), reason: f);
        expect(text, contains('aurumcoin.com'), reason: f);
        expect(text, contains('gold standard'), reason: f);
      }
      final readme = File('README.md').readAsStringSync();
      for (final f in ['TRADEMARKS.md', 'SECURITY.md', 'CONTRIBUTING.md']) {
        expect(readme, contains('($f)'), reason: f);
      }
    });

    test('every status text is in all 8 languages', () {
      final keys = [
        'auiOfficialBuild',
        'auiOfficialCopy',
        'auiOfficialTest',
        'auiOfficialUnlisted',
        'auiOfficialUnknown',
      ];
      for (final l in ['en', 'he', 'es', 'fr', 'de', 'ru', 'zh', 'ar']) {
        final text = File('assets/translations/$l.json').readAsStringSync();
        for (final k in keys) {
          expect(text, contains('"$k"'), reason: '$l $k');
        }
      }
    });
  });
}
