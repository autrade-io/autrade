// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:dragon_charts_flutter/dragon_charts_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/shared/widgets/legal_documents/legal_document_view.dart';
import 'package:web_dex/views/wallet/coin_details/coin_details_info/charts/portfolio_growth_chart.dart';

void testLegalAndChart() {
  group('Legal text layout', () {
    test('English legal text is laid out left to right', () {
      expect(
        legalTextDirection('By using AuTrade you accept.'),
        TextDirection.ltr,
      );
    });

    test('Hebrew legal text is laid out right to left', () {
      expect(legalTextDirection('\u05e9\u05dc\u05d5\u05dd'), TextDirection.rtl);
    });

    test('the leading heading is removed only when it is a top heading', () {
      expect(withoutLeadingTitle('# Title\n\nBody'), 'Body');
      expect(withoutLeadingTitle('## Part\nBody'), '## Part\nBody');
      expect(withoutLeadingTitle('Body'), 'Body');
    });
  });

  group('Legal wording', () {
    const repo = 'https://github.com/autrade-io/autrade';
    final eula = File('assets/legal/eula.md').readAsStringSync();
    final terms = File('assets/legal/terms-of-service.md').readAsStringSync();
    final termsPage = File('web/terms/index.html').readAsStringSync();
    final shouting = RegExp(r'[A-Z]{3,}( [A-Z]{2,}){3,}');

    test('the license and terms open with the open-source paragraph', () {
      for (final doc in [eula, terms]) {
        expect(doc, contains('AuTrade is open source'));
        expect(doc, contains('[github.com/autrade-io/autrade]($repo)'));
        expect(doc, contains('AuTrade never holds them.'));
        expect(
          doc.indexOf('AuTrade is open source'),
          lessThan(doc.indexOf('## ') < 0 ? doc.length : doc.indexOf('## ')),
        );
      }
      expect(termsPage, contains('<a href="$repo">'));
    });

    test('the privacy notice names no Gleec or Komodo service', () {
      final privacy = File(
        'assets/legal/privacy-notice.md',
      ).readAsStringSync().toLowerCase();
      expect(privacy, isNot(contains('gleec')));
      expect(privacy, isNot(contains('komodo')));
      expect(privacy, contains('no history service'));
    });

    test('disclaimers are in sentence case inside a framed box', () {
      expect(shouting.hasMatch(eula), isFalse);
      expect(shouting.hasMatch(terms), isFalse);
      expect(eula, contains('> **The software is provided "as is"'));
      expect('> **'.allMatches(terms).length, 2);
      expect('class="legal-box"'.allMatches(termsPage).length, 2);
    });
  });

  group('Growth chart range', () {
    test('an empty or all-zero series starts at zero', () {
      for (final data in [
        <ChartData>[],
        [ChartData(x: 1, y: 0), ChartData(x: 2, y: 0)],
      ]) {
        final range = growthChartRange(data);
        expect(range.min, 0);
        expect(range.max, 1);
      }
    });

    test('a positive series starts at zero with headroom', () {
      final range = growthChartRange([
        ChartData(x: 1, y: 5),
        ChartData(x: 2, y: 10),
      ]);
      expect(range.min, 0);
      expect(range.max, closeTo(11, 1e-9));
    });

    test('a series below zero keeps the automatic range', () {
      final range = growthChartRange([ChartData(x: 1, y: -2)]);
      expect(range.auto, isTrue);
      expect(range.min, isNull);
    });
  });
}
