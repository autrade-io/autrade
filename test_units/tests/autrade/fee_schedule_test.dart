// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/autrade/fee_schedule.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/views/autrade_info/agents_info_page.dart';
import 'package:web_dex/views/autrade_info/fees_info_page.dart';
import 'package:web_dex/views/autrade_info/help_info_page.dart';

Map<String, dynamic> _feesJson() =>
    jsonDecode(File('web/fees/fees.json').readAsStringSync())
        as Map<String, dynamic>;

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void testFeeSchedule() {
  test('reads the published fees.json', () {
    final s = FeeSchedule.fromJson(_feesJson());
    expect(s.live, isTrue);
    expect(bpsToPercent(s.takerFeeBps), '0.10%');
    expect(bpsToPercent(s.discountFeeBps), '0.05%');
    expect(bpsToPercent(s.makerFeeBps), '0%');
    expect(s.discountLive, isTrue);
    expect(s.feeFloorPerCoin['BTC-segwit'], '0.00000546');
    expect(s.feeFloorPerCoin.containsKey('rule'), isFalse);
    expect(s.engineMinVolumePerCoin['BTC-segwit'], '0.0000546');
    expect(s.minTradeUsdByPair, {'BTC/USDC': 50.0, 'ETH/USDC': 10.0});
    expect(s.bufferMultiplier, 2.0);
    expect(shareToPercent(s.maxNetworkFeeShare!), '2%');
    expect(s.feeAddressSet, isTrue);
  });

  test('loader fetches /fees/fees.json from the app site', () async {
    Uri? asked;
    final s = await loadFeeSchedule(
      uri: Uri.parse('https://autrade.example/fees/fees.json'),
      fetch: (uri) async {
        asked = uri;
        return jsonEncode(_feesJson());
      },
    );
    expect(asked?.path, '/fees/fees.json');
    expect(s.takerFeeBps, 10);
  });

  testWidgets('fees screen shows the rules from fees.json', (tester) async {
    await tester.pumpWidget(
      _wrap(
        FeesInfoPage(loader: () async => FeeSchedule.fromJson(_feesJson())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fee-schedule-view')), findsOneWidget);
    expect(find.text('0.10%'), findsOneWidget);
    expect(find.text(r'$50'), findsOneWidget);
    expect(find.text(r'$10'), findsOneWidget);
    expect(find.text('0.00000546 BTC'), findsOneWidget);
    expect(find.byKey(const Key('fee-addresses')), findsOneWidget);
    expect(find.text('1DmPUNdrnAMfE9KK58P3PQw169DXYNMh3P'), findsOneWidget);
    expect(
      find.text('0x65a9eFdeA24bf2858A3064E1dB56eFc4D8701e47'),
      findsOneWidget,
    );
  });

  testWidgets('the current fee next to the heading turns gold when verified', (
    tester,
  ) async {
    auDiscountProof.value = null;
    await tester.pumpWidget(
      _wrap(
        FeesInfoPage(loader: () async => FeeSchedule.fromJson(_feesJson())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('au-current-fee')), findsOneWidget);
    expect(find.byKey(const Key('au-current-fee-gold')), findsNothing);

    // Verified by the relay but not accepted by the swap engine: 0.10%.
    auDiscountProof.value = AuDiscountProof(
      address: 'AUtestaddress',
      eligible: true,
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('au-current-fee-gold')), findsNothing);

    auDiscountProof.value = AuDiscountProof(
      address: 'AUtestaddress',
      eligible: true,
      applied: true,
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('au-current-fee-gold')), findsOneWidget);
    expect(find.byKey(const Key('au-current-fee')), findsNothing);
    expect(find.textContaining('0.05%'), findsWidgets);

    auDiscountProof.value = AuDiscountProof(
      address: 'AUtestaddress',
      eligible: false,
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('au-current-fee-gold')), findsNothing);
    auDiscountProof.value = null;
  });

  testWidgets('fees screen says so when fees.json cannot be read', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(FeesInfoPage(loader: () => Future.error(Exception('offline')))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fees-load-error')), findsOneWidget);
    expect(find.byKey(const Key('info-file-link-/fees/')), findsOneWidget);
  });

  testWidgets('help and agents screens render with links', (tester) async {
    await tester.pumpWidget(_wrap(const HelpInfoPage()));
    // The in-app help is complete in 8 languages, so it has no full-page link.
    expect(find.byKey(const Key('info-file-link-/help/')), findsNothing);

    await tester.pumpWidget(_wrap(const AgentsInfoPage()));
    for (final path in [
      '/llms.txt',
      '/fees/fees.json',
      '/fees/relay-keys.json',
      '/agents/',
    ]) {
      expect(find.byKey(Key('info-file-link-$path')), findsWidgets);
    }
  });
}
