import 'dart:async';

import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:logging/logging.dart';
import 'package:web_dex/bloc/trading_status/app_geo_status.dart';

/// Reports which trading features are available.
///
/// AuTrade does not use a remote geo-blocking service: the app makes no
/// network call to decide whether trading is allowed, and no IP address or
/// location is sent anywhere for that purpose. Trading is always reported as
/// available; the legal terms explain the user's own responsibility.
class TradingStatusRepository {
  // The SDK parameter is kept so call sites stay unchanged.
  // ignore: avoid_unused_constructor_parameters
  TradingStatusRepository(KomodoDefiSdk sdk);

  final Logger _log = Logger('TradingStatusRepository');

  Future<AppGeoStatus> fetchStatus({bool? forceFail}) async {
    return const AppGeoStatus();
  }

  /// Backward-compatible helper for existing call sites.
  Future<bool> isTradingEnabled({bool? forceFail}) async {
    final status = await fetchStatus(forceFail: forceFail);
    return status.tradingEnabled;
  }

  /// Emits the status once. There is nothing remote to poll.
  Stream<AppGeoStatus> watchTradingStatus({
    Duration pollingInterval = const Duration(minutes: 1),
    Object? backoffStrategy,
    bool? forceFail,
  }) async* {
    _log.fine('Trading status is local only; emitting once');
    yield await fetchStatus(forceFail: forceFail);
  }

  void dispose() {}
}
