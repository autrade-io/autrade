// AuTrade: backup price sources are asked only when the main one fails.
import 'package:komodo_cex_market_data/src/_core_index.dart';
import 'package:komodo_cex_market_data/src/repository_fallback_mixin.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart';
import 'package:test/test.dart';

abstract class _CountingRepo implements CexRepository {
  int supportsCalls = 0;
  bool fail = false;

  @override
  Future<bool> supports(
    AssetId assetId,
    QuoteCurrency fiatCurrency,
    PriceRequestType requestType,
  ) async {
    supportsCalls++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RepoA extends _CountingRepo {}

class _RepoB extends _CountingRepo {}

class _Prices with RepositoryFallbackMixin {
  _Prices(this.priceRepositories);

  @override
  final List<CexRepository> priceRepositories;

  @override
  final RepositorySelectionStrategy selectionStrategy =
      DefaultRepositorySelectionStrategy();
}

final _asset = AssetId(
  id: 'BTC',
  name: 'BTC',
  symbol: AssetSymbol(assetConfigId: 'BTC'),
  chainId: AssetChainId(chainId: 0),
  derivationPath: null,
  subClass: CoinSubClass.utxo,
);

void main() {
  test('selection asks one source when the first supports the asset', () async {
    final a = _RepoA();
    final b = _RepoB();
    final picked = await DefaultRepositorySelectionStrategy().selectRepository(
      assetId: _asset,
      fiatCurrency: FiatCurrency.usd,
      requestType: PriceRequestType.currentPrice,
      availableRepositories: [a, b],
    );
    expect(picked, isNotNull);
    expect(a.supportsCalls + b.supportsCalls, 1);
  });

  test('a successful fetch never touches the backup source', () async {
    final a = _RepoA();
    final b = _RepoB();
    final prices = _Prices([a, b]);
    final used = <CexRepository>[];
    await prices.tryRepositoriesInOrder<int>(
      _asset,
      FiatCurrency.usd,
      PriceRequestType.currentPrice,
      (repo) async {
        used.add(repo);
        return 1;
      },
      'price',
    );
    expect(used, hasLength(1));
    expect(a.supportsCalls + b.supportsCalls, 1);
  });

  test('the backup source is used when the first one fails', () async {
    final a = _RepoA();
    final b = _RepoB();
    final prices = _Prices([a, b]);
    final used = <CexRepository>[];
    final result = await prices.tryRepositoriesInOrder<int>(
      _asset,
      FiatCurrency.usd,
      PriceRequestType.currentPrice,
      (repo) async {
        used.add(repo);
        if (used.length == 1) throw Exception('down');
        return 2;
      },
      'price',
    );
    expect(result, 2);
    expect(used, hasLength(2));
    expect(used[0], isNot(same(used[1])));
  });
}
