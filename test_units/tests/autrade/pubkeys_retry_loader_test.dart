import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart';
import 'package:web_dex/bloc/coins_bloc/pubkeys_retry_loader.dart';

final AssetId _eth = AssetId(
  id: 'ETH',
  name: 'Ethereum',
  symbol: AssetSymbol(assetConfigId: 'ETH'),
  chainId: AssetChainId(chainId: 1),
  derivationPath: null,
  subClass: CoinSubClass.erc20,
);

AssetPubkeys _keys(List<String> addresses) => AssetPubkeys(
  assetId: _eth,
  keys: [
    for (final a in addresses)
      PubkeyInfo(
        address: a,
        derivationPath: null,
        chain: null,
        balance: BalanceInfo.zero(),
        coinTicker: 'ETH',
      ),
  ],
  availableAddressesCount: 0,
  syncStatus: SyncStatusEnum.success,
);

const _addr = '0x1111111111111111111111111111111111111111';
const _addr2 = '0x2222222222222222222222222222222222222222';

PubkeysRetryLoader _loader({
  required Future<AssetPubkeys> Function(String) fetch,
  required List<AssetPubkeys> loaded,
  Stream<AssetPubkeys> Function(String)? watch,
  bool Function()? isWaiting,
  Duration fetchTimeout = const Duration(seconds: 1),
}) => PubkeysRetryLoader(
  fetch: fetch,
  watch: watch,
  isWaiting: isWaiting,
  onLoaded: (_, p) => loaded.add(p),
  firstDelay: const Duration(milliseconds: 5),
  maxDelay: const Duration(milliseconds: 20),
  waitStep: const Duration(milliseconds: 5),
  fetchTimeout: fetchTimeout,
  maxAttempts: 10,
);

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void testPubkeysRetryLoader() {
  test('a failed first read is tried again without a redraw', () async {
    var calls = 0;
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetch: (_) async {
        calls++;
        if (calls == 1) throw Exception('node not ready');
        return _keys([_addr]);
      },
    );
    loader.request('ETH');
    await _until(() => loaded.isNotEmpty);
    expect(calls, 2);
    expect(loaded.single.keys.single.address, _addr);
    await loader.close();
  });

  test('an empty address list counts as not loaded yet', () async {
    var calls = 0;
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetch: (_) async => ++calls < 3 ? _keys([]) : _keys([_addr]),
    );
    loader.request('ETH');
    await _until(() => loaded.isNotEmpty);
    expect(calls, 3);
    expect(loaded.single.keys, isNotEmpty);
    await loader.close();
  });

  test('a read that never answers is tried again after its time limit', () async {
    var calls = 0;
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetchTimeout: const Duration(milliseconds: 30),
      fetch: (_) {
        calls++;
        if (calls == 1) return Completer<AssetPubkeys>().future;
        return Future.value(_keys([_addr]));
      },
    );
    loader.request('ETH');
    await _until(() => loaded.isNotEmpty);
    expect(calls, 2);
    await loader.close();
  });

  test('while the coins are starting, a request waits and is not dropped',
      () async {
    var starting = true;
    var calls = 0;
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      isWaiting: () => starting,
      fetch: (_) async {
        calls++;
        return _keys([_addr]);
      },
    );
    loader.request('ETH');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(calls, 0);
    starting = false;
    await _until(() => loaded.isNotEmpty);
    expect(calls, 1);
    await loader.close();
  });

  test('many requests for one coin run a single load', () async {
    var calls = 0;
    final gate = Completer<void>();
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetch: (_) async {
        calls++;
        await gate.future;
        return _keys([_addr]);
      },
    );
    for (var i = 0; i < 5; i++) {
      loader.request('ETH');
    }
    gate.complete();
    await _until(() => loaded.isNotEmpty);
    expect(calls, 1);
    await loader.close();
  });

  test('after the first load, later address changes reach the list',
      () async {
    final updates = StreamController<AssetPubkeys>.broadcast();
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetch: (_) async => _keys([_addr]),
      watch: (_) => updates.stream,
    );
    loader.request('ETH');
    await _until(() => loaded.isNotEmpty);
    expect(loader.isWatching('ETH'), isTrue);
    updates.add(_keys([_addr, _addr2]));
    await _until(() => loaded.length == 2);
    expect(loaded.last.keys.length, 2);
    await loader.close();
    await updates.close();
  });

  test('a wallet change stops loads and updates of the old wallet', () async {
    final gate = Completer<void>();
    final loaded = <AssetPubkeys>[];
    final loader = _loader(
      loaded: loaded,
      fetch: (_) async {
        await gate.future;
        return _keys([_addr]);
      },
    );
    loader.request('ETH');
    await loader.reset();
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(loaded, isEmpty);
    expect(loader.isLoading('ETH'), isFalse);
    await loader.close();
  });

  test('the pause between tries grows and stops at its limit', () {
    final loader = PubkeysRetryLoader(
      fetch: (_) async => _keys([_addr]),
      onLoaded: (_, __) {},
    );
    expect(loader.delayFor(0), const Duration(seconds: 3));
    expect(loader.delayFor(1), const Duration(seconds: 6));
    expect(loader.delayFor(10), const Duration(seconds: 30));
  });
}
