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
