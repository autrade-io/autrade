import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_dex/bloc/settings/settings_bloc.dart';
import 'package:web_dex/bloc/settings/settings_event.dart';
import 'package:web_dex/bloc/settings/settings_state.dart';
import 'package:web_dex/model/stored_settings.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/views/wallet/wallet_page/common/au_coin_row.dart';

class _Settings extends Cubit<SettingsState> implements SettingsBloc {
  _Settings({bool hideBalances = false})
    : super(
        SettingsState.fromStored(
          StoredSettings.initial().copyWith(hideBalances: hideBalances),
        ),
      );

  @override
  void add(SettingsEvent event) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuDiscountService _relay(Object body, [int status = 200]) => AuDiscountService(
  client: MockClient(
    (request) async => http.Response(jsonEncode(body), status),
  ),
  relayUrl: 'http://127.0.0.1:8787/',
);

Map<String, Object> _balance(String confirmed, String waiting, bool meets) => {
  'confirmed_au': confirmed,
  'waiting_au': waiting,
  'meets_minimum': meets,
  'check': {'block_height': 1000},
};

const _sampleAddress = '15fg4Kj5RNS8RoUnecYFEFp7FAL1SVFVMV';

Future<void> _pumpWallet(
  WidgetTester tester,
  AuDiscountService service, {
  bool hideIfEmpty = false,
  bool hideBalances = false,
}) async {
  final settings = _Settings(hideBalances: hideBalances);
  addTearDown(settings.close);
  await tester.runAsync(() async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider<SettingsBloc>.value(
            value: settings,
            child: SizedBox(
              width: 1000,
              child: AuWalletCoinRow(
                hideIfEmpty: hideIfEmpty,
                service: service,
                readAddress: () async => _sampleAddress,
              ),
            ),
          ),
        ),
      ),
    );
    // The balance read runs on real timers.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pump();
}

/// Unmounts the row and lets the scrolling-text timers run out.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

String _balanceText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('au-coin-balance'))).data!;

const _newKeys = [
  'auiCoinOffer',
  'auiCoinJoin',
  'auiCoinHoldGives',
  'auiCoinMember',
  'auiCoinHoldOnly',
  'auiCoinConfirming',
];

void testAuCoinRow() {
  group('AU coin row:', () {
    test('search keeps the row for AU and AurumCoin only', () {
      expect(auCoinRowMatches(''), isTrue);
      expect(auCoinRowMatches('  '), isTrue);
      expect(auCoinRowMatches('au'), isTrue);
      expect(auCoinRowMatches('AU '), isTrue);
      expect(auCoinRowMatches('aurum'), isTrue);
      expect(auCoinRowMatches('AurumCoin'), isTrue);
      expect(auCoinRowMatches('btc'), isFalse);
      expect(auCoinRowMatches('usdc'), isFalse);
      expect(auCoinRowMatches('ethereum'), isFalse);
    });

    test('member state comes from the 0.001 AU minimum', () {
      expect(auCoinRowState(null), AuCoinRowState.unknown);
      expect(
        auCoinRowState(
          const AuBalance(confirmed: '0', waiting: '0', meetsMinimum: false),
        ),
        AuCoinRowState.notMember,
      );
      expect(
        auCoinRowState(
          const AuBalance(confirmed: '0.001', waiting: '0', meetsMinimum: true),
        ),
        AuCoinRowState.member,
      );
    });

    test('an empty AU balance means nothing confirmed and nothing coming', () {
      expect(auCoinRowIsEmpty(null), isTrue);
      expect(
        auCoinRowIsEmpty(
          const AuBalance(confirmed: '0', waiting: '0', meetsMinimum: false),
        ),
        isTrue,
      );
      expect(
        auCoinRowIsEmpty(
          const AuBalance(
            confirmed: '0',
            waiting: '0.001',
            meetsMinimum: false,
          ),
        ),
        isFalse,
      );
      expect(
        auCoinRowIsEmpty(
          const AuBalance(
            confirmed: '0.0005',
            waiting: '0',
            meetsMinimum: false,
          ),
        ),
        isFalse,
      );
    });

    test('amounts stay left to right inside right-to-left text', () {
      expect(auAmountText('0.001'), '\u20660.001 AU\u2069');
    });

    test('the new texts are in all 8 languages', () {
      for (final locale in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
        final map =
            jsonDecode(
                  File('assets/translations/$locale.json').readAsStringSync(),
                )
                as Map<String, dynamic>;
        for (final key in _newKeys) {
          final text = map[key];
          expect(text, isA<String>(), reason: '$locale $key');
          expect((text as String).trim(), isNotEmpty, reason: '$locale $key');
        }
        expect(map['auiCoinConfirming'], contains('{}'), reason: locale);
        // The offer and the button say what AU gives, with no price.
        for (final key in ['auiCoinOffer', 'auiCoinJoin', 'auiCoinHoldGives']) {
          expect(
            RegExp(r'[$€₪]').hasMatch(map[key] as String),
            isFalse,
            reason: '$locale $key',
          );
        }
        expect(map['auiCoinOffer'], contains('0'), reason: locale);
      }
    });

    test('the AU row has no price, no 24h change and no chart', () {
      final src = File(
        'lib/views/wallet/wallet_page/common/au_coin_row.dart',
      ).readAsStringSync();
      expect(src.contains('TrendPercentageText'), isFalse);
      expect(src.contains('CoinSparkline'), isFalse);
      expect(src.contains('getPriceForAsset'), isFalse);
      expect(src.contains('NumberFormat.currency'), isFalse);
      // It does not touch the swap code.
      expect(src.contains('views/dex'), isFalse);
      expect(src.contains('bloc/taker'), isFalse);
    });

    test('the AU row uses the official AurumCoin logo file', () {
      final file = File(auCoinLogoAsset);
      expect(file.existsSync(), isTrue);
      final bytes = file.readAsBytesSync();
      // A PNG file.
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(
        File('pubspec.yaml').readAsStringSync().contains('- assets/logo/'),
        isTrue,
      );
    });

    test('the Wallet page shows the AU row after the coins', () {
      final src = File(
        'lib/views/wallet/wallet_page/wallet_main/wallet_main.dart',
      ).readAsStringSync();
      final offer = src.indexOf('AuOfferCoinRow()');
      final wallet = src.indexOf('AuWalletCoinRow(');
      final list = src.indexOf('return CoinListView(');
      final note = src.indexOf(
        'const SliverToBoxAdapter(child: PricesSourceNote())',
      );
      expect(offer, greaterThan(list));
      expect(wallet, greaterThan(list));
      expect(note, greaterThan(offer));
      expect(src.contains('auCoinRowMatches(searchPhrase)'), isTrue);
      expect(src.contains('hideZeroBalanceAssets'), isTrue);
    });

    testWidgets('before a wallet: offer and join button, no price', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SizedBox(width: 1000, child: AuOfferCoinRow())),
        ),
      );
      expect(find.byKey(const Key('au-coin-logo')), findsOneWidget);
      expect(find.text(auCoinName), findsOneWidget);
      expect(find.text(auCoinTicker), findsWidgets);
      expect(find.byKey(const Key('au-coin-offer')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-name')), findsOneWidget);
      expect(find.textContaining('\$'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('wallet with 0 AU: balance, what it gives, join button', (
      tester,
    ) async {
      await _pumpWallet(tester, _relay(_balance('0', '0', false)));
      expect(_balanceText(tester), auAmountText('0'));
      expect(find.byKey(const Key('au-coin-gives')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-member')), findsNothing);
      expect(find.textContaining('\$'), findsNothing);
      await _finish(tester);
    });

    testWidgets('wallet with 0.001 AU or more: member, no join button', (
      tester,
    ) async {
      await _pumpWallet(tester, _relay(_balance('0.0017', '0', true)));
      expect(_balanceText(tester), auAmountText('0.0017'));
      expect(find.byKey(const Key('au-coin-waiting')), findsNothing);
      expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsNothing);
      expect(find.byKey(const Key('au-coin-gives')), findsNothing);
      await _finish(tester);
    });

    testWidgets('AU on its way shows as still confirming', (tester) async {
      await _pumpWallet(tester, _relay(_balance('0', '0.001', false)));
      expect(_balanceText(tester), auAmountText('0'));
      expect(find.byKey(const Key('au-coin-waiting')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('service down: -- and the join button stays', (tester) async {
      await _pumpWallet(tester, _relay({'error': 'x'}, 503));
      expect(_balanceText(tester), auAmountText('--'));
      expect(find.byKey(const Key('au-coin-join')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _finish(tester);
    });

    testWidgets('hide 0 balance assets hides an empty AU row only', (
      tester,
    ) async {
      await _pumpWallet(
        tester,
        _relay(_balance('0', '0', false)),
        hideIfEmpty: true,
      );
      expect(find.byKey(const Key('au-coin-balance')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await _pumpWallet(
        tester,
        _relay(_balance('0.002', '0', true)),
        hideIfEmpty: true,
      );
      expect(find.byKey(const Key('au-coin-balance')), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('hidden balances hide the AU amount too', (tester) async {
      await _pumpWallet(
        tester,
        _relay(_balance('0.0017', '0.001', true)),
        hideBalances: true,
      );
      expect(_balanceText(tester).contains('0.0017'), isFalse);
      expect(find.byKey(const Key('au-coin-waiting')), findsNothing);
      expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
      await _finish(tester);
    });
  });
}
