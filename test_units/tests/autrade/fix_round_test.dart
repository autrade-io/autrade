// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/bloc/version_info/version_info_bloc.dart';
import 'package:web_dex/services/feedback/app_feedback_wrapper.dart';
import 'package:web_dex/services/feedback/custom_feedback_form.dart';
import 'package:web_dex/services/feedback/feedback_models.dart';
import 'package:web_dex/services/feedback/providers/autrade_report_provider.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/au_discount_page.dart';
import 'package:web_dex/views/settings/widgets/general_settings/app_version_number.dart';

void testFixRound() {
  test('the browser zoom keys and ctrl-wheel are left to the browser', () {
    final html = File('web/index.html').readAsStringSync();
    const script = '/services/browser_zoom/browser_zoom.js';
    expect(html, contains(script));
    // It must load before Flutter adds its own listeners.
    expect(
      html.indexOf(script),
      lessThan(html.indexOf('flutter_bootstrap.js')),
    );
    final js = File('web$script').readAsStringSync();
    expect(js, contains('stopImmediatePropagation'));
    expect(js, isNot(contains('preventDefault')));
    expect(js, contains('"wheel"'));
  });

  testWidgets('the version card shows one line until details are opened', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppVersionCard(
            state: VersionInfoLoaded(
              appVersion: '0.1.0',
              commitHash: 'abcdef12',
              buildDate: '2026-12-22',
              apiCommitHash: '1234abcd',
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('app-version-line')), findsOneWidget);
    expect(find.textContaining('2026-12-22'), findsNothing);
    await tester.tap(find.byKey(const Key('app-version-details')));
    await tester.pump();
    expect(find.textContaining('2026-12-22'), findsOneWidget);
    // Let the copy fields' timers finish.
    await tester.pump(const Duration(seconds: 10));
  });

  test('reports: two types, our own service only, no wallet data', () {
    expect(reportTypes, [FeedbackType.bugReport, FeedbackType.featureRequest]);
    expect(
      File(
        'lib/services/feedback/providers/trello_feedback_provider.dart',
      ).existsSync(),
      isFalse,
    );
    final service = File(
      'lib/services/feedback/feedback_service.dart',
    ).readAsStringSync();
    expect(service, isNot(contains("'wallet'")));
    expect(service, isNot(contains('baseUrl')));
    expect(service, isNot(contains('exportRecentLogs')));
    expect(AutradeReportProvider(endpoint: '').isAvailable, isFalse);
    expect(
      AutradeReportProvider(endpoint: 'http://x/v1/report').isAvailable,
      isFalse,
    );

    final body = AutradeReportProvider.body(
      description: 'Order book cut off',
      screenshot: Uint8List.fromList([1, 2, 3]),
      type: 'featureRequest',
      metadata: {
        'contactDetails': ' a@example.com ',
        'app_version': '0.1.0',
        'wallet': 'should not be sent',
      },
    );
    expect(body['type'], 'suggestion');
    expect(body['email'], 'a@example.com');
    expect(jsonEncode(body), isNot(contains('should not be sent')));
    expect((body['meta'] as Map).keys, ['app_version']);
  });

  test('the side menu has Report a bug between Terms and llms.txt', () {
    final src = File(
      'lib/views/common/main_menu/info_links.dart',
    ).readAsStringSync();
    final terms = src.indexOf("'info-link-terms'");
    final report = src.indexOf("'info-link-report'");
    final llms = src.indexOf("'info-link-llms'");
    expect(terms < report && report < llms, isTrue);
    // The whole row opens the report window; no extra small button.
    expect(src, isNot(contains('info-link-report-button')));
  });

  test('the app sends reports to the AuTrade Worker by default', () {
    expect(
      AutradeReportProvider.defaultEndpoint,
      'https://report.autrade.io/v1/report',
    );
    expect(AutradeReportProvider.fromEnvironment().isAvailable, isTrue);
    final wrangler = File(
      'tools/au-report-worker/wrangler.jsonc',
    ).readAsStringSync();
    expect(wrangler, contains('report.autrade.io'));
    expect(wrangler, contains('"observability": { "enabled": false }'));
    // The recipient is set in the dashboard, not in the source.
    expect(wrangler, isNot(contains('REPORT_TO":')));
  });

  test('every new text is in all 8 languages', () {
    const keys = [
      'auiTechDetails',
      'auiTechDetailsHide',
      'auiWalletGetAu',
      'auiSaleRetry',
      'auiReportTitle',
      'auiReportErrUnreachable',
      'auiReportSuggestion',
      'auiReportSeedWarning',
      'auiReportCoinsHelp',
      'auiReportPrivacy',
      'auiReportNotAvailable',
      'auiReportSent',
      'auiReportErrRateLimited',
      'auiReportErrSecret',
      'auiReportErrBusy',
      'auiComparedToCexInfo',
      'auiOrderBookEmpty',
    ];
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in keys) {
        expect(texts[key], isA<String>(), reason: '$lang $key');
      }
    }
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(en['auiComparedToCexInfo'], contains('Binance'));
    // No email address in what the site shows (Dec 24): only "try again".
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in ['auiReportNotAvailable', 'auiReportErrUnreachable']) {
        expect(texts[key], isNot(contains('@')), reason: '$lang $key');
      }
    }
    expect(en['auiReportErrUnreachable'], contains('try again later'));
    expect(
      File('assets/legal/privacy-notice.md').readAsStringSync(),
      isNot(contains('@autrade.io')),
    );
    expect(
      File('assets/legal/privacy-notice.md').readAsStringSync(),
      contains('Bug reports'),
    );
  });

  test(
    'the report window uses AuTrade colours, fonts and the app language',
    () {
      for (final b in Brightness.values) {
        final t = AppFeedbackWrapper.formTheme(b);
        expect(t.colorScheme.primary, isIn([autradeCharcoal, autradeGold]));
        expect(t.textTheme.bodyMedium?.fontFamilyFallback, contains('Heebo'));
      }
      expect(AppFeedbackWrapper.drawColors, contains(autradeGold));
      final src = File(
        'lib/services/feedback/app_feedback_wrapper.dart',
      ).readAsStringSync();
      expect(
        src,
        contains('localeOverride: EasyLocalization.of(context)?.locale'),
      );
    },
  );

  test('Hebrew has a bundled fallback font, so no font server is asked', () {
    final boot = File('web/flutter_bootstrap.js').readAsStringSync();
    expect(boot, contains('fontFallbackBaseUrl: "/fonts/fallback/"'));
    final dir = Directory('web/fonts/fallback/notosanshebrew/v46');
    final files = dir.listSync().whereType<File>().toList();
    expect(files.length, 1);
    final head = files.single.readAsBytesSync().sublist(0, 4);
    expect(String.fromCharCodes(head), 'wOF2');
    expect(
      File('web/fonts/fallback/notosanshebrew/OFL.txt').existsSync(),
      isTrue,
    );
  });

  test('the GPL section 7 terms and attribution are in every notice', () {
    const attribution = 'Based on AuTrade.io and AurumCoin.com';
    const links = [
      'https://autrade.io',
      'https://aurumcoin.com',
      'https://github.com/autrade-io/autrade',
    ];
    final terms = File('ADDITIONAL-TERMS').readAsStringSync();
    expect(
      File('assets/legal/AUTRADE-ADDITIONAL-TERMS.txt').readAsStringSync(),
      terms,
    );
    expect(terms, contains('7(b)'));
    expect(terms, contains('7(e)'));
    for (final f in [
      'ADDITIONAL-TERMS',
      'NOTICE',
      'assets/legal/AUTRADE-NOTICE.txt',
      'README.md',
    ]) {
      final text = File(f).readAsStringSync();
      expect(text, contains(attribution), reason: f);
      for (final l in links) {
        expect(text, contains(l), reason: '$f $l');
      }
    }
    expect(
      File('NOTICE').readAsStringSync(),
      File('assets/legal/AUTRADE-NOTICE.txt').readAsStringSync(),
    );
    // No duty to promote anything: that would be a further restriction.
    for (final f in ['ADDITIONAL-TERMS', 'NOTICE', 'README.md']) {
      final text = File(f).readAsStringSync().toLowerCase();
      expect(text, isNot(contains('must list')), reason: f);
      expect(text, isNot(contains('must promote')), reason: f);
    }
    expect(AutradeAttribution.text, attribution);
    expect(AutradeAttribution.links.map((l) => l.$2), links);
  });

  test('the vision line is part of the attribution everywhere', () {
    const vision = AutradeAttribution.vision;
    expect(vision, contains('AurumCoin.com'));
    expect(vision, contains('gold standard'));
    for (final f in [
      'ADDITIONAL-TERMS',
      'assets/legal/AUTRADE-ADDITIONAL-TERMS.txt',
      'NOTICE',
      'assets/legal/AUTRADE-NOTICE.txt',
      'README.md',
    ]) {
      final text = File(f)
          .readAsStringSync()
          .replaceAll(RegExp(r'\n\s*>?\s*'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(text, contains(vision), reason: f);
    }
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(en['auiVision'], vision);
    for (final l in ['he', 'es', 'fr', 'de', 'ru', 'zh', 'ar']) {
      final t =
          jsonDecode(File('assets/translations/$l.json').readAsStringSync())
              as Map<String, dynamic>;
      final v = t['auiVision'] as String;
      expect(v, isNot(vision), reason: l);
      expect(v, contains('AuTrade.io'), reason: l);
      expect(v, contains('AurumCoin.com'), reason: l);
    }
  });

  testWidgets('the version card always shows the attribution', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppVersionCard(
            state: VersionInfoLoaded(appVersion: '0.1.0', commitHash: 'abc'),
            fetchReleases: _noList,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('autrade-attribution')), findsOneWidget);
    // Shown through the translations (the key is shown when none loaded).
    expect(find.text(LocaleKeys.auiBasedOn), findsOneWidget);
    expect(find.byKey(const Key('autrade-vision')), findsOneWidget);
    expect(find.text(LocaleKeys.auiVision), findsOneWidget);
  });

  test('the app uses the hosted relay and its published key', () {
    expect(autradeRelayUrl, 'https://relay.autrade.io');
    final keys =
        jsonDecode(File('web/fees/relay-keys.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(keys['live'], isTrue);
    final list = keys['keys'] as List;
    expect(list.single['kid'], 'relay-btc1');
    expect(list.single['alg'], 'ES256K');
    expect(
      list.single['public_key'],
      '03894f3b1a78e17ca608eb21908d06d1f7d12193596b86c51ea1d0880aa09fa331',
    );
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final e in texts.entries) {
        expect(
          '${e.value}'.contains('start-au-relay'),
          isFalse,
          reason: '$lang ${e.key}',
        );
      }
    }
    final relay = File('tools/au-relay/src/server.js').readAsStringSync();
    expect(relay, contains('AUTRADE_RELAY_TRUST_PROXY'));
  });

  testWidgets('the AU service status is green when running, red otherwise', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(auServiceStatusColor(ctx, true), const Color(0xFF2E7D32));
    expect(auServiceStatusColor(ctx, false), Theme.of(ctx).colorScheme.error);
    expect(auServiceStatusColor(ctx, null), isNull);
  });

  test('the AurumCoin wallet steps come before the status on the page', () {
    final page = File(
      'lib/views/autrade_info/au_discount_page.dart',
    ).readAsStringSync();
    final build = page.substring(page.indexOf('return InfoPageCard('));
    final steps = build.indexOf('LocaleKeys.auiHoldOtherTitle');
    expect(steps, greaterThan(0));
    expect(steps, lessThan(build.indexOf('_ServiceStatus(')));
    expect(steps, lessThan(build.indexOf('AuDiscountStatus()')));
    expect(page, contains('child: Wrap('));
  });

  test('the new AU page texts are in every language', () {
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final t =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(t['auiHoldOtherTitle'], contains('AurumCoin'), reason: lang);
      expect(t['auiHoldOtherTitle'], contains('1 mAU'), reason: lang);
      expect(t['auiAuSignOnce'], contains('0.001 AU'), reason: lang);
      expect(t['auiHoldAlternative'], contains('AurumCoin'), reason: lang);
      // The sign-once sentence moved out of the Status paragraph.
      expect(t['auiAuLimit'], contains('10'), reason: lang);
      expect(t['auiAuLimit'], contains('{}'), reason: lang);
      expect(t['auiAuLimit'], isNot(contains('0.001')), reason: lang);
    }
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(
      en['auiHoldOtherTitle'],
      'Use an external AurumCoin wallet to prove you hold 1 mAU',
    );
    final page = File(
      'lib/views/autrade_info/au_discount_page.dart',
    ).readAsStringSync();
    expect(
      page.indexOf('auiAuSignOnce'),
      lessThan(page.indexOf('auiHoldOtherTitle')),
    );
  });
}

Future<Set<String>?> _noList() async => null;
