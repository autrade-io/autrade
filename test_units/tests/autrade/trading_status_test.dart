// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/mm2/mm2_api/rpc/best_orders/best_orders.dart';
import 'package:web_dex/model/autrade/trading_status.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart'
    show AssetChainId, AssetId, AssetSymbol, CoinSubClass;
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/model/stored_settings.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/shared/widgets/disclaimer/eula_tos_checkboxes.dart';
import 'package:web_dex/views/wallets_manager/widgets/wallet_type_list_item.dart';
import 'package:web_dex/views/wallets_manager/widgets/wallets_type_list.dart';
import 'package:web_dex/views/autrade_info/trading_status_banner.dart';
import 'package:web_dex/views/dex/simple/confirm/swap_confirm_notice.dart';
import 'package:web_dex/views/dex/simple/form/common/dex_small_button.dart';
import 'package:web_dex/views/dex/simple/form/tables/table_utils.dart';

BestOrder _order(String coin) => BestOrder(
  price: Rational.one,
  maxVolume: Rational.one,
  minVolume: Rational.zero,
  coin: coin,
  address: const OrderAddress(
    addressType: AddressType.transparent,
    addressData: '',
  ),
  uuid: coin,
);

void testTradingStatus() {
  test('fees.json reports the same trading status as the build', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final status = json['trading_status'] as Map<String, dynamic>;
    expect(status['trading_enabled'], autradeTradingEnabled);
    expect(
      status['code'],
      autradeTradingEnabled ? 'trading_enabled' : 'trading_disabled',
    );
    if (autradeTradingEnabled) {
      expect(status['reason'], isNull);
      expect(status['stage'], autradeTradingStage);
      expect(status['real_funds'], isTrue);
    } else {
      expect(status['reason'], autradeTradingDisabledReason);
    }
    expect((status['pairs'] as List).toSet(), autradePairs);
    expect(json['live'], autradeTradingEnabled);
  });

  test('the published fee key and addresses match the engine notes', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final fee = json['fee_address'] as Map<String, dynamic>;
    const pubkey =
        '026d382603180e55ffcd14fd02d5ef63e4dbbd926db50e19ea8b4e3c1a1d95136f';
    const btc = '1DmPUNdrnAMfE9KK58P3PQw169DXYNMh3P';
    const eth = '0x65a9eFdeA24bf2858A3064E1dB56eFc4D8701e47';
    expect(fee['set'], isTrue);
    expect(fee['pubkey'], pubkey);
    expect(fee['btc'], btc);
    expect(fee['eth_and_usdc'], eth);
    for (final page in [
      'web/llms.txt',
      'web/fees/index.html',
      'web/agents/index.html',
    ]) {
      final text = File(page).readAsStringSync();
      for (final v in [pubkey, btc, eth]) {
        expect(text, contains(v), reason: page);
      }
      expect(text, isNot(contains('placeholder')), reason: page);
    }
  });

  test('the project market maker address is published (CHARTER)', () {
    const bot = '0x64FBa4e3F436fA8Ec9131BAd792183C40A0EBcF0';
    for (final page in ['web/llms.txt', 'web/fees/index.html']) {
      final text = File(page).readAsStringSync();
      expect(text, contains(bot), reason: page);
      expect(text, contains('market-maker'), reason: page);
    }
    expect(
      File('CHARTER.md').readAsStringSync(),
      contains('/fees/#market-maker'),
    );
  });

  test('llms.txt states the trading status in machine-readable lines', () {
    final text = File('web/llms.txt').readAsStringSync();
    expect(text, contains('status: trading_enabled'));
    expect(text, contains('stage: $autradeTradingStage'));
    expect(text, contains('trading_enabled: true'));
    expect(text, contains('real_funds: true'));
  });

  test('only BTC/USDC and ETH/USDC are AuTrade pairs', () {
    expect(isAutradePair('BTC-segwit', 'USDC-ERC20'), isTrue);
    expect(isAutradePair('USDC-ERC20', 'ETH'), isTrue);
    expect(isAutradePair('ETH', 'BTC-segwit'), isFalse);
  });

  test('selling ETH lists USDC and not BTC', () {
    final orders = [_order('USDC-ERC20'), _order('BTC-segwit')];
    final kept = keepAutradePairOrders('ETH', orders);
    expect(kept.map((o) => o.coin), ['USDC-ERC20']);
    expect(keepAutradePairOrders(null, orders), orders);
  });

  testWidgets('the banner says trading is off, and is gone while it is on', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: false)),
      ),
    );
    expect(find.byKey(const Key('trading-status-banner')), findsOneWidget);
    expect(find.byKey(const Key('trading-status-details')), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TradingStatusBanner(enabled: true)),
      ),
    );
    expect(find.byKey(const Key('trading-status-banner')), findsNothing);
    expect(find.byKey(const Key('real-money-banner')), findsNothing);
    expect(find.byKey(const Key('trading-status-details')), findsNothing);
  });

  test('trading is on by default, with no warning strip texts left', () {
    expect(autradeTradingEnabled, isTrue);
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final key in ['auiRealMoneyBanner', 'auiRealMoneyShort']) {
        expect(texts.containsKey(key), isFalse, reason: '$lang $key');
      }
      for (final key in ['auiTradingOffBanner', 'auiTradingOffShort']) {
        expect(texts[key], isA<String>(), reason: '$lang $key');
      }
    }
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(en['auiPreviewNote'], contains('real funds'));
    // Calm, honest wording, no fear words, in every language.
    for (final key in [
      'auiPreviewNote',
      'alphaVersionWarningTitle',
      'alphaVersionWarningDescription',
      'auiPhaseNow',
      'seedPhraseSuccessBody',
    ]) {
      final v = en[key] as String;
      for (final word in [
        'small amounts',
        'bugs',
        'preview',
        'Preview',
        'testers',
        'Be careful',
      ]) {
        expect(v, isNot(contains(word)), reason: key);
      }
    }
    for (final page in [
      'web/help/index.html',
      'web/fees/index.html',
      'web/agents/index.html',
      'web/llms.txt',
      'web/fees/fees.json',
    ]) {
      final text = File(page).readAsStringSync();
      expect(text, isNot(contains('may contain bugs')), reason: page);
      expect(text, isNot(contains('small amounts')), reason: page);
    }
    for (final entry in en.entries) {
      final v = entry.value;
      if (v is String) {
        expect(v, isNot(contains('no fee address')), reason: entry.key);
      }
    }
  });

  testWidgets('a small balance button still works with no login state', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: DexSmallButton('Max', (_) => taps++))),
    );
    await tester.tap(find.text('Max'));
    expect(taps, 1);
  });

  test('the 0.05% tier is applied, and no text says otherwise', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final discount = json['discount'] as Map<String, dynamic>;
    expect(discount['live'], isTrue);
    expect(discount['status'], 'active');
    expect(discount.containsKey('phase'), isFalse);
    expect(discount['proof_works'], isTrue);
    expect(discount['applied_to_trades'], isTrue);
    expect(discount['taker_sends_if_valid_for_seconds'], 180);
    expect(discount.containsKey('activates_when'), isFalse);
    final status = json['trading_status'] as Map<String, dynamic>;
    expect(status['works_now'], contains('au_discount'));
    expect(status['not_running_yet'], isNot(contains('au_discount_applied')));

    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(texts.containsKey('auiAuTradingOff'), isFalse, reason: lang);
      expect(texts.containsKey('auiAuYourRateNotActive'), isFalse);
      expect(
        texts['auiAuHowApplied'],
        contains(RegExp('0[.,]05')),
        reason: lang,
      );
      expect(
        texts['auiAuSwapVerified'],
        contains(RegExp('0[.,]05')),
        reason: lang,
      );
      expect(texts['auiAuSwapVerified'], isNot(contains('0.10')));
      expect(texts['auiAuSwapVerified'], isNot(contains('0,10')));
    }
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(en['feeTiersAuProof'], isNot(contains('not applied')));

    for (final page in [
      'web/llms.txt',
      'web/fees/index.html',
      'web/agents/index.html',
      'web/help/index.html',
      'web/fees/fees.json',
      'web/fees/relay-keys.json',
      'README.md',
    ]) {
      final text = File(page).readAsStringSync();
      expect(text, isNot(contains('not applied')), reason: page);
      expect(text, isNot(contains('does not apply the 0.05%')), reason: page);
    }
    expect(
      File('web/llms.txt').readAsStringSync(),
      contains('autrade_set_au_attestation'),
    );

    // The AU proof works now, so no text about the 0.05% rate may call it
    // phase B, in any language.
    final phaseB = RegExp(
      '(phase|fase|Phase|\u044d\u0442\u0430\u043f|\u0627\u0644\u0645\u0631\u062d\u0644\u0629|\u05e9\u05dc\u05d1)\\s*B|B\\s*\u9636\u6bb5',
    );
    for (final lang in ['en', 'es', 'fr', 'de', 'ru', 'zh', 'ar', 'he']) {
      final texts =
          jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final entry in texts.entries) {
        final v = entry.value;
        if (v is String && (v.contains('0.05') || v.contains('0,05'))) {
          expect(phaseB.hasMatch(v), isFalse, reason: '$lang ${entry.key}');
        }
      }
    }
    for (final page in [
      'web/llms.txt',
      'web/fees/index.html',
      'web/agents/index.html',
      'web/help/index.html',
    ]) {
      for (final line in File(page).readAsLinesSync()) {
        if (line.contains('0.05%')) {
          expect(phaseB.hasMatch(line), isFalse, reason: '$page: $line');
        }
      }
    }
  });

  test('the loading screen shows the full logo and no third-party script', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('/icons/autrade_logo_full.jpg'));
    expect(File('web/icons/autrade_logo_full.jpg').existsSync(), isTrue);
    expect(html, isNot(contains('cloudflareinsights')));
  });

  testWidgets('the confirm notice covers refunds and keeping the app open', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SwapConfirmNotice.taker())),
    );
    expect(find.text(LocaleKeys.costBreakdownFeeNotRefunded), findsOneWidget);
    expect(find.text(LocaleKeys.auiKeepOpenTaker), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SwapConfirmNotice.maker())),
    );
    expect(find.text(LocaleKeys.auiMakerConfirmNotice), findsOneWidget);
  });

  test('settings: test coins off and no weak passwords by default', () {
    final fresh = StoredSettings.initial();
    expect(fresh.testCoinsEnabled, isFalse);
    expect(fresh.weakPasswordsAllowed, isFalse);
    final old = StoredSettings.fromJson({
      'themeModeIndex': 0,
      'weakPasswordsAllowed': true,
      'testCoinsEnabled': true,
    });
    expect(old.weakPasswordsAllowed, isFalse);
    expect(old.testCoinsEnabled, isFalse);
    final chosen = StoredSettings.fromJson(
      fresh.copyWith(testCoinsEnabled: true).toJson(),
    );
    expect(chosen.testCoinsEnabled, isTrue);
  });

  test('AuTrade has its own version number', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // 0.2.0 from the 2027-0101 release, 0.2.1 for the Wallet scrollbar fix
    // (see docs/RELEASES.md). Every release raises it, so Settings shows it.
    expect(pubspec, contains('\nversion: 0.2.1+3\n'));
    final doc = File('docs/RELEASES.md').readAsStringSync();
    expect(doc, contains('`0.2.0`'));
  });

  // Expected values are the Hebrew labels, written as escapes.
  test('Hebrew names for the order types', () {
    final he =
        jsonDecode(File('assets/translations/he.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(
      he['takerOrder'],
      '\u05e7\u05d1\u05dc\u05ea \u05d4\u05e6\u05e2\u05d4',
    );
    expect(
      he['makerOrder'],
      '\u05e4\u05e8\u05e1\u05d5\u05dd \u05d4\u05e6\u05e2\u05d4',
    );
  });

  test(
    'the coin icons, ERC badge, coin list and seed nodes are in the source',
    () {
      const base = 'sdk/packages/komodo_defi_framework/assets';
      for (final f in [
        'coin_icons/png/btc.png',
        'coin_icons/png/eth.png',
        'coin_icons/png/usdc.png',
        'coin_icons/png/erc.png',
        'config/coins.json',
        'config/coins_config.json',
        'config/seed_nodes.json',
      ]) {
        expect(File('$base/$f').existsSync(), isTrue, reason: f);
      }
      final html = File('web/index.html').readAsStringSync();
      expect(html, isNot(contains('assets/config/coins.json"')));
    },
  );

  test('no Komodo or Gleec server in the bundled network config', () {
    final banned = RegExp(
      r'gleec|kmdefi|cipig|decker\.im|dragon-seed|komodoplatform',
      caseSensitive: false,
    );
    const base = 'sdk/packages/komodo_defi_framework/assets/config';
    for (final f in ['coins.json', 'coins_config.json', 'seed_nodes.json']) {
      final text = File('$base/$f').readAsStringSync();
      expect(banned.hasMatch(text), isFalse, reason: f);
    }
    final seeds =
        jsonDecode(File('$base/seed_nodes.json').readAsStringSync()) as List;
    for (final seed in seeds) {
      expect((seed as Map)['host'], endsWith('.autrade.io'));
    }
    for (final f in [
      'lib/shared/constants.dart',
      'lib/3p_api/faucet/faucet.dart',
      'lib/bloc/fiat/base_fiat_provider.dart',
      'web/index.html',
      'web/llms.txt',
    ]) {
      final text = File(f).readAsStringSync();
      expect(
        RegExp(r'https?://[a-z0-9.-]*(gleec|kmdefi|cipig)').hasMatch(text),
        isFalse,
        reason: f,
      );
    }
  });

  test('BTC is listed as not running until AuTrade has its own BTC server', () {
    final json =
        jsonDecode(File('web/fees/fees.json').readAsStringSync())
            as Map<String, dynamic>;
    final status = json['trading_status'] as Map<String, dynamic>;
    expect(status['works_now'], contains('order_book'));
    expect(status['not_running_yet'], contains('btc_balances'));
    expect(status['not_running_yet'], contains('btc_swaps'));
    final why = status['why_not_running'] as Map<String, dynamic>;
    for (final item in status['not_running_yet'] as List) {
      expect(why[item], isA<String>(), reason: '$item');
    }
  });

  testWidgets('the terms checkbox starts unticked and ticks only on a tap', (
    tester,
  ) async {
    final changes = <bool>[];
    var ticked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => EulaTosCheckboxes(
              isChecked: ticked,
              onCheck: (v) {
                changes.add(v);
                setState(() => ticked = v);
              },
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.check), findsNothing);
    await tester.tap(find.byKey(const Key('checkbox-eula-tos')));
    await tester.pump();
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(changes, [true]);
  });

  testWidgets('connect options: no Keplr, hardware and MetaMask are phase B', (
    tester,
  ) async {
    // Desktop, as in a browser on a computer, where the hardware option shows.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WalletsTypeList(onWalletTypeClick: (_) {}),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('wallet-type-list-item-keplr')), findsNothing);
    for (final type in [WalletType.trezor, WalletType.metamask]) {
      expect(
        find.byKey(Key('wallet-type-phase-b-${type.name}')),
        findsOneWidget,
      );
    }
    expect(find.byType(WalletTypeListItem), findsNWidgets(3));
    debugDefaultTargetPlatformOverride = null;
  });

  test('ETH and USDC are always-on coins, and BTC once its switch is on', () {
    for (final abbr in ['ETH', 'USDC-ERC20']) {
      expect(isAutradeCoreCoin(abbr), isTrue, reason: abbr);
    }
    expect(isAutradeCoreCoin('BTC-segwit'), autradeBtcEnabled);
    expect(isAutradeCoreCoin('DOC'), isFalse);
  });

  test('ETH is shown as plain "Ethereum"', () {
    final eth = AssetId(
      id: 'ETH',
      name: 'Ethereum',
      symbol: AssetSymbol(assetConfigId: 'ETH'),
      chainId: AssetChainId(chainId: 1),
      derivationPath: null,
      subClass: CoinSubClass.erc20,
    );
    expect(eth.displayName, 'Ethereum');
  });
}
