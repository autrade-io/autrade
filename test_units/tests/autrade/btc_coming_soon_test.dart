// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_defi_types/komodo_defi_type_utils.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/bloc/trading_status/app_geo_status.dart';
import 'package:web_dex/bloc/trading_status/trading_status_bloc.dart';
import 'package:web_dex/views/wallet/wallet_page/common/coming_soon_coin_row.dart';

AssetId _asset(String id, CoinSubClass subClass, int chainId) => AssetId(
  id: id,
  name: id,
  symbol: AssetSymbol(assetConfigId: id),
  chainId: AssetChainId(chainId: chainId),
  derivationPath: null,
  subClass: subClass,
);

/// Skips the tests that describe the build with Bitcoin off.
const Object _offOnly = autradeBtcEnabled
    ? 'Bitcoin is on in this build'
    : false;

void testBtcComingSoon() {
  final btc = _asset(autradeBtcCoinId, CoinSubClass.utxo, 0);
  final eth = _asset('ETH', CoinSubClass.erc20, 1);
  final usdc = _asset('USDC-ERC20', CoinSubClass.erc20, 1);

  test(
    'the default build keeps Bitcoin off until its server runs',
    skip: _offOnly,
    () {
      expect(autradeBtcEnabled, isFalse);
      expect(autradeComingSoonCoins, [autradeBtcCoinId]);
      expect(isAutradeComingSoon(autradeBtcCoinId), isTrue);
      expect(isAutradeComingSoon('ETH'), isFalse);
      expect(isAutradeComingSoon('USDC-ERC20'), isFalse);
    },
  );

  test('a new empty wallet starts with ETH and USDC only', skip: _offOnly, () {
    expect(enabledByDefaultCoins, ['ETH', 'USDC-ERC20']);
    expect(isAutradeCoreCoin(autradeBtcCoinId), isFalse);
    expect(defaultDexCoin, 'ETH');
  });

  test(
    'Bitcoin counts as blocked for sign-in, activation and trading',
    skip: _offOnly,
    () {
      const geo = AppGeoStatus();
      expect(geo.isAssetBlocked(btc), isTrue);
      expect(geo.isAssetBlocked(eth), isFalse);
      expect(geo.isAssetBlocked(usdc), isFalse);
      expect(geo.tradingEnabled, isTrue);

      final state = TradingStatusLoadSuccess();
      expect(state.isAssetBlocked(btc), isTrue);
      expect(state.canTradeAssets([btc, usdc]), isFalse);
      expect(state.canTradeAssets([eth, usdc]), isTrue);
    },
  );

  test('coin activation drops coming-soon coins, whatever screen asks', () {
    final repo = File('lib/bloc/coins_bloc/coins_repo.dart').readAsStringSync();
    final start = repo.indexOf('Future<void> activateAssetsSync(');
    final guard = repo.indexOf('isAutradeComingSoon(a.id.id)', start);
    final signedIn = repo.indexOf('_kdfSdk.auth.isSignedIn()', start);
    expect(guard, greaterThan(start));
    expect(guard, lessThan(signedIn));
  });

  test('wallet addresses are asked again once the first start finishes', () {
    final bloc = File('lib/bloc/coins_bloc/coins_bloc.dart').readAsStringSync();
    final flag = bloc.indexOf(
      '_isInitialActivationInProgress = false;\n'
      '          // Address requests made while the coins were starting',
    );
    expect(flag, greaterThan(0));
    final retry = bloc.indexOf('add(CoinsPubkeysRequested(coinId));', flag);
    expect(retry, greaterThan(flag));
  });

  test('the engine password never goes into an error text', () {
    final wasm = File(
      'sdk/packages/komodo_defi_framework/lib/src/operations/'
      'kdf_operations_wasm.dart',
    ).readAsStringSync();
    expect(wasm.contains(r'Request: $request'), isFalse);
    expect(
      RegExp(r'Request: \$\{request\.censored\(\)\}').allMatches(wasm).length,
      greaterThanOrEqualTo(5),
    );
    final redacted = <String, dynamic>{
      'method': 'version',
      'userpass': 'secret-value',
    }.censored();
    expect(redacted.toString().contains('secret-value'), isFalse);
  });

  test('the coming-soon texts exist in all 8 languages', () {
    const langs = ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he'];
    for (final lang in langs) {
      final map =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in ['auiCoinComingSoon', 'auiComingSoonCoinsNote']) {
        final text = map[key] as String?;
        expect(text, isNotNull, reason: '$lang $key');
        expect(text!.trim(), isNotEmpty, reason: '$lang $key');
      }
      expect(
        (map['auiComingSoonCoinsNote'] as String).contains('BTC'),
        isTrue,
        reason: lang,
      );
    }
  });

  test('the wallet search finds the Bitcoin row by name or ticker', () {
    expect(comingSoonRowMatches(autradeBtcCoinId, ''), isTrue);
    expect(comingSoonRowMatches(autradeBtcCoinId, 'bit'), isTrue);
    expect(comingSoonRowMatches(autradeBtcCoinId, 'BTC'), isTrue);
    expect(comingSoonRowMatches(autradeBtcCoinId, 'eth'), isFalse);
  });

  testWidgets(
    'the Bitcoin row shows its name and "coming soon", no balance',
    skip: !identical(_offOnly, false),
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              child: Column(
                children: [
                  ComingSoonCoinRow(abbr: autradeBtcCoinId),
                  ComingSoonCoinsNote(),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const Key('coming-soon-coin-row-btc-segwit')),
        findsOneWidget,
      );
      expect(find.text('Bitcoin'), findsOneWidget);
      expect(find.text('BTC'), findsOneWidget);
      expect(find.byKey(const Key('coming-soon-label')), findsOneWidget);
      expect(find.byKey(const Key('coming-soon-coins-note')), findsOneWidget);
      expect(find.textContaining('\$'), findsNothing);
    },
  );
}
