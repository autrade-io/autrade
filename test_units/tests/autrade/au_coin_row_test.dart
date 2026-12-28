// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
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
import 'package:web_dex/services/au_hold/au_sale_service.dart';
import 'package:web_dex/views/autrade_info/au_hold_card.dart';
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

/// A public sample address standing for a linked AurumCoin address.
const _externalAddress = '1BoatSLRHtKNngkdXEeobR76b53LETtpyT';

/// A relay that answers each address with its own balance.
AuDiscountService _relayByAddress(Map<String, Map<String, Object>> byAddress) =>
    AuDiscountService(
      client: MockClient((request) async {
        final address = (jsonDecode(request.body) as Map)['address'];
        final body = byAddress[address];
        return body == null
            ? http.Response(jsonEncode({'error': 'x'}), 503)
            : http.Response(jsonEncode(body), 200);
      }),
      relayUrl: 'http://127.0.0.1:8787/',
    );

AuDiscountProof _proof(
  String address, {
  bool eligible = true,
  bool applied = true,
  Duration left = const Duration(minutes: 9),
}) => AuDiscountProof(
  address: address,
  eligible: eligible,
  applied: applied,
  expiresAt: DateTime.now().add(left),
);

Future<void> _pumpWallet(
  WidgetTester tester,
  AuDiscountService service, {
  bool hideIfEmpty = false,
  bool hideBalances = false,
  ValueNotifier<String?>? linked,
  ValueNotifier<AuDiscountProof?>? proof,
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
                linkedAddress: linked ?? ValueNotifier<String?>(null),
                proof: proof ?? ValueNotifier<AuDiscountProof?>(null),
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
  'auiCoinLinkedFrom',
  'auiAuClubMember',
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

    test('an active discount from any address makes a member', () {
      final now = DateTime.now();
      expect(auCoinRowState(null, discount: true), AuCoinRowState.member);
      expect(
        auCoinRowState(
          const AuBalance(confirmed: '0', waiting: '0', meetsMinimum: false),
          discount: true,
        ),
        AuCoinRowState.member,
      );
      expect(auCoinRowHasDiscount(null, null, now), isFalse);
      expect(
        auCoinRowHasDiscount(_proof(_externalAddress), _externalAddress, now),
        isTrue,
      );
      expect(auCoinRowHasDiscount(_proof(_externalAddress), null, now), isTrue);
      // A proof for another address than the linked one does not count.
      expect(
        auCoinRowHasDiscount(_proof(_externalAddress), _sampleAddress, now),
        isFalse,
      );
      // Not applied by the engine, below the minimum, or expired: no discount.
      expect(
        auCoinRowHasDiscount(
          _proof(_externalAddress, applied: false),
          null,
          now,
        ),
        isFalse,
      );
      expect(
        auCoinRowHasDiscount(
          _proof(_externalAddress, eligible: false),
          null,
          now,
        ),
        isFalse,
      );
      expect(
        auCoinRowHasDiscount(
          _proof(_externalAddress, left: const Duration(minutes: -1)),
          null,
          now,
        ),
        isFalse,
      );
    });

    test('the row shows the linked address, else the wallet\'s own', () {
      expect(
        auCoinRowAddress(linked: _externalAddress, hold: _sampleAddress),
        _externalAddress,
      );
      expect(auCoinRowAddress(hold: _sampleAddress), _sampleAddress);
      expect(auCoinRowAddress(), isNull);
      expect(auShortAddress(_externalAddress), '1BoatS\u2026tpyT');
      expect(auShortAddress('short'), 'short');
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
        expect(map['auiCoinLinkedFrom'], contains('{}'), reason: locale);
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

    testWidgets(
      'discount from a linked AurumCoin address: member, its balance',
      (tester) async {
        final linked = ValueNotifier<String?>(_externalAddress);
        final proof = ValueNotifier<AuDiscountProof?>(_proof(_externalAddress));
        await _pumpWallet(
          tester,
          _relayByAddress({
            _sampleAddress: _balance('0', '0', false),
            _externalAddress: _balance('0.0017', '0', true),
          }),
          linked: linked,
          proof: proof,
        );
        expect(_balanceText(tester), auAmountText('0.0017'));
        expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
        expect(find.byKey(const Key('au-coin-linked')), findsOneWidget);
        expect(find.byKey(const Key('au-coin-join')), findsNothing);
        await _finish(tester);
      },
    );

    testWidgets('active discount stays a member while the relay is down', (
      tester,
    ) async {
      await _pumpWallet(
        tester,
        _relayByAddress({}),
        linked: ValueNotifier<String?>(_externalAddress),
        proof: ValueNotifier<AuDiscountProof?>(_proof(_externalAddress)),
        hideIfEmpty: true,
      );
      expect(_balanceText(tester), auAmountText('--'));
      expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsNothing);
      await _finish(tester);
    });

    testWidgets('own AU address linked: no extra address line', (tester) async {
      await _pumpWallet(
        tester,
        _relayByAddress({_sampleAddress: _balance('0.002', '0', true)}),
        linked: ValueNotifier<String?>(_sampleAddress),
        proof: ValueNotifier<AuDiscountProof?>(_proof(_sampleAddress)),
      );
      expect(_balanceText(tester), auAmountText('0.002'));
      expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-linked')), findsNothing);
      await _finish(tester);
    });

    testWidgets('a link that arrives later switches the row to member', (
      tester,
    ) async {
      final linked = ValueNotifier<String?>(null);
      final proof = ValueNotifier<AuDiscountProof?>(null);
      await _pumpWallet(
        tester,
        _relayByAddress({
          _sampleAddress: _balance('0', '0', false),
          _externalAddress: _balance('0.0017', '0', true),
        }),
        linked: linked,
        proof: proof,
      );
      expect(find.byKey(const Key('au-coin-join')), findsOneWidget);
      await tester.runAsync(() async {
        linked.value = _externalAddress;
        proof.value = _proof(_externalAddress);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(_balanceText(tester), auAmountText('0.0017'));
      expect(find.byKey(const Key('au-coin-member')), findsOneWidget);
      expect(find.byKey(const Key('au-coin-join')), findsNothing);
      await _finish(tester);
    });

    Future<void> pumpSale(
      WidgetTester tester, {
      String? linked,
      AuDiscountProof? proof,
    }) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AuSaleSection(
                  service: AuSaleService(
                    client: MockClient((_) async => throw Exception('down')),
                    saleUrl: 'http://127.0.0.1:8788/',
                    pageHost: 'localhost',
                  ),
                  linkedAddress: ValueNotifier<String?>(linked),
                  proof: ValueNotifier<AuDiscountProof?>(proof),
                ),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    }

    testWidgets('AU page, member: one gold line, no offer or buy button', (
      tester,
    ) async {
      await pumpSale(
        tester,
        linked: _externalAddress,
        proof: _proof(_externalAddress),
      );
      expect(find.byKey(const Key('au-club-member')), findsOneWidget);
      expect(find.text('auiAuClubMember'), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      // Why AU is not traded yet moves under "For advanced users".
      expect(find.byKey(const Key('au-club-member-advanced')), findsOneWidget);
      expect(find.text('auiSaleTitle'), findsNothing);
      expect(find.text('auiSaleStart'), findsNothing);
      expect(find.byKey(const Key('au-sale-unreachable')), findsNothing);
      await _finish(tester);
    });

    testWidgets('AU page, no discount: "Don\'t have AU?" as before', (
      tester,
    ) async {
      await pumpSale(tester);
      expect(find.byKey(const Key('au-club-member')), findsNothing);
      expect(find.text('auiSaleTitle'), findsOneWidget);
      expect(find.text('auiSaleStart'), findsOneWidget);
      expect(find.byKey(const Key('au-sale-unreachable')), findsOneWidget);
      // An expired proof or one for another address is no membership.
      await tester.pumpWidget(const SizedBox());
      await pumpSale(
        tester,
        linked: _sampleAddress,
        proof: _proof(_externalAddress),
      );
      expect(find.byKey(const Key('au-club-member')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await pumpSale(
        tester,
        proof: _proof(_externalAddress, left: const Duration(minutes: -1)),
      );
      expect(find.byKey(const Key('au-club-member')), findsNothing);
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
