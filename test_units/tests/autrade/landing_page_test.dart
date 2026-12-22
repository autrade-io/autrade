import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/router/routes.dart';
import 'package:web_dex/views/autrade_info/landing_page.dart';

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
      expect(note, contains('not a promise'));
      expect(note, contains('not an investment offer'));
      final all = _landingKeys.map((k) => en[k] as String).join(' ');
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
