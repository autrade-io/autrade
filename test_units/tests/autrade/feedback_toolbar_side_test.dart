// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// ignore_for_file: implementation_imports

import 'dart:io';

import 'package:feedback/feedback.dart';
import 'package:feedback/src/controls_column.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the bug report screen in [direction] and returns the toolbar's and
/// the app screenshot's rectangles once the opening animation has finished.
Future<(Rect, Rect)> _openReport(
  WidgetTester tester,
  TextDirection direction, {
  String? locale,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: direction,
        // As in the app: the report window takes the app's language, and
        // that language sets the direction.
        child: BetterFeedback(
          localeOverride: Locale(
            direction == TextDirection.rtl ? locale ?? 'he' : locale ?? 'en',
          ),
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('open'),
                  onPressed: () => BetterFeedback.of(context).show((_) {}),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  final Rect toolbar = tester.getRect(find.byType(ControlsColumn));
  final Rect app = tester.getRect(find.byKey(const Key('open')));
  return (toolbar, app);
}

void testFeedbackToolbarSide() {
  group('bug report drawing toolbar', () {
    testWidgets('sits left of the screenshot in left-to-right languages', (
      tester,
    ) async {
      for (final l in ['en', 'es', 'fr', 'de', 'ru', 'zh']) {
        final (toolbar, app) = await _openReport(
          tester,
          TextDirection.ltr,
          locale: l,
        );
        expect(toolbar.right, lessThanOrEqualTo(app.left), reason: l);
        expect(toolbar.left, greaterThanOrEqualTo(0), reason: l);
      }
    });

    testWidgets('stays right of the screenshot in right-to-left languages', (
      tester,
    ) async {
      for (final l in ['he', 'ar']) {
        final (toolbar, app) = await _openReport(
          tester,
          TextDirection.rtl,
          locale: l,
        );
        expect(toolbar.left, greaterThanOrEqualTo(app.right), reason: l);
        expect(toolbar.right, lessThanOrEqualTo(1600), reason: l);
      }
    });

    test('the app uses the kept copy, with its licence and change note', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('path: packages/feedback'));
      expect(File('packages/feedback/LICENSE').existsSync(), isTrue);
      expect(
        File('packages/feedback/LICENSE').readAsStringSync(),
        contains('Apache License'),
      );
      expect(
        File('packages/feedback/AUTRADE-CHANGES.md').readAsStringSync(),
        contains('feedback_widget.dart'),
      );
    });
  });
}
