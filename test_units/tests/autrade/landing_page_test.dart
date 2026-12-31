// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/router/routes.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/autrade_info/landing_page.dart';
import 'package:web_dex/views/autrade_info/landing_roadmap.dart';

const _landingKeys = [
  'auiHomeMenu',
  'auiLandingKicker',
  'auiLandingHeadline',
  'auiLandingLead',
  'auiLandingOpenWallet',
  'auiLandingVisionTitle',
  'auiLandingStep1Title',
  'auiLandingStep1',
  'auiLandingStep2Title',
  'auiLandingStep2',
  'auiLandingStep3Title',
  'auiLandingStep3',
  'auiLandingNote',
  'auiLandingPrinciplesTitle',
  'auiLandingPrinciple1',
  'auiLandingPrinciple2',
  'auiLandingPrinciple3',
  'auiDisclaimerLabel',
  'auiDisclaimerText',
];

String _read(String path) => File(path).readAsStringSync();

void testLandingPage() {
  group('AuTrade opening page', () {
    test('opens at "/" and the logo leads to it', () {
      expect(HomeRoutePath().location, '/');
      expect(MainMenuValue.home.isDisabledWhenWalletOnly, isFalse);
      final parser = _read('lib/router/parsers/root_route_parser.dart');
      expect(parser, contains('_HomeRouteParser()'));
      final delegate = _read('lib/router/navigators/app_router_delegate.dart');
      expect(delegate, contains('configurationToSet is HomeRoutePath'));
      expect(delegate, contains('MainMenuValue.home: HomeRoutePath()'));
      final menu = _read('lib/views/common/main_menu/main_menu_desktop.dart');
      expect(menu, contains('routingState.selectedMenu = MainMenuValue.home;'));
      for (final path in [
        'lib/router/navigators/page_content/page_content_router_delegate.dart',
        'lib/router/navigators/page_menu/page_menu_router_delegate.dart',
      ]) {
        expect(_read(path), contains('return const AuLandingPage();'));
      }
      expect(
        _read('lib/views/common/main_menu/main_menu_bar_mobile.dart'),
        contains('value: MainMenuValue.home'),
      );
    });

    test('every language has the page text', () {
      for (final locale in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(_read('assets/translations/$locale.json'))
                as Map<String, dynamic>;
        for (final key in _landingKeys) {
          final text = map[key] as String?;
          expect(text, isNotNull, reason: '$locale $key');
          expect(text!.trim(), isNotEmpty, reason: '$locale $key');
        }
      }
    });

    test('the vision reads as a direction, not a promise or an offer', () {
      final en =
          jsonDecode(_read('assets/translations/en.json'))
              as Map<String, dynamic>;
      final note = en['auiLandingNote'] as String;
      // The vision line, then how the checklist works.
      expect(note, startsWith(en['auiVision'] as String));
      expect(note, endsWith('the checklist shows what works today.'));
      final all = [
        ..._landingKeys,
        for (final step in auRoadmap) ...step.map((i) => i.textKey),
      ].map((k) => en[k] as String).join(' ');
      for (final word in [
        'guarantee',
        'profit',
        'redeemable',
        'is backed by gold',
        'will be backed',
        'buy gold',
      ]) {
        expect(all.toLowerCase(), isNot(contains(word)), reason: word);
      }
      // The page does not open with fees.
      for (final key in ['auiLandingHeadline', 'auiLandingLead']) {
        expect((en[key] as String).contains('0.05'), isFalse, reason: key);
      }
    });

    testWidgets('note boxes look like the aurumcoin.com disclaimer', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InfoNote(label: 'Disclaimer:', text: 'Text'),
          ),
        ),
      );
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(InfoNote),
          matching: find.byType(Container),
        ),
      );
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.color, const Color(0xFFF9F9F9));
      final border = decoration.border! as BorderDirectional;
      expect(border.start.color, autradeGoldDeep);
      expect(border.start.width, 5);
      expect(find.textContaining('Disclaimer:', findRichText: true), findsOne);
    });

    test('the opening page and static pages end with the disclaimer', () {
      expect(
        _read('lib/views/autrade_info/landing_page.dart'),
        contains('const AuDisclaimerNote()'),
      );
      for (final page in ['agents', 'fees', 'help']) {
        final html = _read('web/$page/index.html');
        expect(html, contains('<strong>Disclaimer:</strong>'), reason: page);
      }
      for (final page in ['agents', 'fees', 'help', 'terms']) {
        final html = _read('web/$page/index.html');
        expect(html, contains('border-left:5px solid #9C8B27'), reason: page);
        expect(html, isNot(contains('border-left:3px')), reason: page);
      }
      final en =
          jsonDecode(_read('assets/translations/en.json'))
              as Map<String, dynamic>;
      expect(
        en['auiDisclaimerText'],
        contains('financial or investment advice'),
      );
      // Calm wording, the same on the app and the web pages.
      const disclaimer =
          'Nothing on AuTrade is financial or investment advice. AuTrade is '
          'open-source, non-custodial software, provided as is. Do your own '
          'research before making financial decisions.';
      expect(en['auiDisclaimerText'], disclaimer);
      for (final page in ['agents', 'fees', 'help']) {
        expect(_read('web/$page/index.html'), contains(disclaimer));
      }
      for (final lang in ['he', 'es', 'fr', 'de', 'ru', 'zh', 'ar']) {
        final texts =
            jsonDecode(_read('assets/translations/$lang.json'))
                as Map<String, dynamic>;
        expect(texts['auiDisclaimerText'], isNot(en['auiDisclaimerText']));
        expect(texts['auiDisclaimerText'], contains('AuTrade'), reason: lang);
      }
    });

    test('every checklist line is in all 8 languages', () {
      final keys = [
        'auiRoadmapDone',
        'auiRoadmapNotYet',
        for (final step in auRoadmap) ...step.map((i) => i.textKey),
      ];
      for (final locale in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(_read('assets/translations/$locale.json'))
                as Map<String, dynamic>;
        for (final key in keys) {
          expect(
            (map[key] as String?)?.trim(),
            isNotEmpty,
            reason: '$locale $key',
          );
        }
      }
    });

    test('the checklist marks what works today', () {
      expect(auRoadmap.length, 3);
      expect(auRoadmap[0].where((i) => i.done).length, 7);
      final btc = auRoadmap[0].last;
      expect(
        auRoadmap[0].firstWhere((i) => i.textKey == 'auiRoadmapBot').done,
        isTrue, // The project's bot quotes ETH/USDC since Dec 31.
      );
      expect(btc.textKey, 'auiRoadmapBtc');
      expect(btc.done, isFalse); // Bitcoin is off in this build.
      for (final step in auRoadmap.skip(1)) {
        expect(step.every((i) => !i.done), isTrue);
      }
      expect(auRoadmap[1].length, 7);
      final en =
          jsonDecode(_read('assets/translations/en.json'))
              as Map<String, dynamic>;
      // AU is bought with BTC, not given away, and AU trading waits for the
      // coin's own rules.
      expect(en['auiRoadmapGetAu'], startsWith('Convert 0.001 BTC'));
      expect(en['auiRoadmapAuTrading'], contains('enforcement rules'));
      expect(en['auiLandingStep3'], startsWith("AurumCoin's aim is an open"));
      expect(en['auiLandingStep3'], isNot(contains('describes')));
      // The charter says the gold line is a vision, not something that
      // exists today.
      final charter = _read('CHARTER.md');
      expect(
        charter,
        contains('part of our vision, not something that exists today'),
      );
      expect(charter, isNot(contains('cannot be exchanged for gold')));
      expect(auRoadmap[2].length, 2);
    });

    Future<void> pumpPage(
      WidgetTester tester,
      Size size, {
      bool rtl = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: const Scaffold(body: AuLandingPage()),
          ),
        ),
      );
      await tester.pump();
    }

    // Highlighted (shade, strong frame, filled number) or plain.
    bool highlighted(WidgetTester tester, int n) {
      final card = find.byKey(Key('au-landing-step-$n'));
      final box = tester.widget<AnimatedContainer>(
        find.descendant(of: card, matching: find.byType(AnimatedContainer)),
      );
      final deco = box.decoration! as BoxDecoration;
      final surface = Theme.of(tester.element(card)).colorScheme.surface;
      final badge = tester
          .widgetList<Container>(
            find.descendant(of: card, matching: find.byType(Container)),
          )
          .firstWhere(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).shape == BoxShape.circle,
          );
      final filled = (badge.decoration! as BoxDecoration).color!.a == 1.0;
      final shaded = deco.color != surface;
      final strong = ((deco.border! as Border).top.width) == 2;
      // All three parts always go together.
      expect(shaded, filled, reason: 'card $n shade vs number');
      expect(strong, filled, reason: 'card $n frame vs number');
      return filled;
    }

    Color borderOf(WidgetTester tester, int n) {
      final box = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(Key('au-landing-step-$n')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      return border.top.color;
    }

    for (final size in const [Size(1100, 800), Size(390, 700)]) {
      testWidgets('a tap opens a step and its checklist at '
          '${size.width.toInt()}', (tester) async {
        await pumpPage(tester, size);
        // On load: no checklist, the goal (step 3) has the strong frame.
        for (var n = 1; n <= 3; n++) {
          expect(find.byKey(Key('au-landing-checklist-$n')), findsNothing);
        }
        final strong = borderOf(tester, 3);
        final soft = borderOf(tester, 1);
        expect(strong, isNot(soft));
        expect(borderOf(tester, 2), soft);
        expect(
          [for (var n = 1; n <= 3; n++) highlighted(tester, n)],
          [false, false, true],
        );

        await tester.ensureVisible(find.byKey(const Key('au-landing-step-1')));
        await tester.tap(find.byKey(const Key('au-landing-step-1')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('au-landing-checklist-1')), findsOneWidget);
        expect(borderOf(tester, 1), strong);
        // Only the open step is highlighted; the goal turns plain too.
        expect(borderOf(tester, 2), soft);
        expect(borderOf(tester, 3), soft);
        expect(
          [for (var n = 1; n <= 3; n++) highlighted(tester, n)],
          [true, false, false],
        );
        expect(
          find.byKey(const Key('au-roadmap-done-auiRoadmapWallet')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('au-roadmap-todo-auiRoadmapBtc')),
          findsOneWidget,
        );

        // No grey hover or focus tint, and an open card does not stretch
        // the closed ones.
        for (var n = 1; n <= 3; n++) {
          final box = tester.widget<AnimatedContainer>(
            find.descendant(
              of: find.byKey(Key('au-landing-step-$n')),
              matching: find.byType(AnimatedContainer),
            ),
          );
          expect(box.decoration, isNotNull);
          final ink = tester.widget<InkWell>(
            find.byKey(Key('au-landing-step-$n')),
          );
          expect(
            ink.overlayColor?.resolve({WidgetState.hovered}),
            Colors.transparent,
          );
          expect(
            ink.overlayColor?.resolve({WidgetState.focused}),
            Colors.transparent,
          );
        }
        if (size.width > 720) {
          final open = tester.getSize(
            find.byKey(const Key('au-landing-step-1')),
          );
          final closed = tester.getSize(
            find.byKey(const Key('au-landing-step-2')),
          );
          expect(closed.height, lessThan(open.height));
        }

        // Another step: only one open at a time.
        await tester.ensureVisible(find.byKey(const Key('au-landing-step-2')));
        await tester.tap(find.byKey(const Key('au-landing-step-2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('au-landing-checklist-1')), findsNothing);
        expect(find.byKey(const Key('au-landing-checklist-2')), findsOneWidget);
        expect(borderOf(tester, 2), strong);
        expect(borderOf(tester, 1), soft);
        expect(borderOf(tester, 3), soft);
        expect(
          [for (var n = 1; n <= 3; n++) highlighted(tester, n)],
          [false, true, false],
        );

        // The same step again closes it and the page is as on load.
        await tester.ensureVisible(find.byKey(const Key('au-landing-step-2')));
        await tester.tap(find.byKey(const Key('au-landing-step-2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('au-landing-checklist-2')), findsNothing);
        expect(borderOf(tester, 3), strong);
        expect(borderOf(tester, 2), soft);
        expect(
          [for (var n = 1; n <= 3; n++) highlighted(tester, n)],
          [false, false, true],
        );
      });
    }

    testWidgets('a step opens from the keyboard and says it is expanded', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpPage(tester, const Size(1100, 800));
      final step = find.byKey(const Key('au-landing-step-3'));
      Focus.of(
        tester.element(
          find.descendant(of: step, matching: find.byType(AnimatedContainer)),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('au-landing-checklist-3')), findsOneWidget);
      final data = tester.getSemantics(step).getSemanticsData();
      expect(data.flagsCollection.isExpanded, Tristate.isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('au-landing-checklist-3')), findsNothing);
      handle.dispose();
    });

    testWidgets('right to left: steps open and lay out without errors', (
      tester,
    ) async {
      for (final size in const [Size(1100, 800), Size(390, 700)]) {
        await pumpPage(tester, size, rtl: true);
        for (var n = 1; n <= 3; n++) {
          final step = find.byKey(Key('au-landing-step-$n'));
          await tester.ensureVisible(step);
          await tester.tap(step);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(Key('au-landing-checklist-$n')), findsOneWidget);
        }
      }
    });

    for (final size in const [Size(1100, 700), Size(390, 640)]) {
      testWidgets('page builds and reaches its end at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: AuLandingPage())),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('au-landing-hero')), findsOneWidget);
        expect(find.byKey(const Key('au-landing-open-wallet')), findsOneWidget);
        expect(find.byKey(const Key('au-landing-step-3')), findsOneWidget);
        final note = find.byKey(const Key('au-landing-note'));
        await tester.ensureVisible(note);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(note).bottom, lessThanOrEqualTo(size.height));
      });
    }
  });
}
