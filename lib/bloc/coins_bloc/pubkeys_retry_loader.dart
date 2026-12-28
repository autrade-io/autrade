// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:async';
import 'dart:math' as math;

import 'package:komodo_defi_types/komodo_defi_types.dart';

/// Loads each coin's addresses for the wallet list until they arrive, then
/// keeps them up to date.
///
/// A load that fails, hangs, or brings back no address is tried again after a
/// growing pause, without waiting for the list to redraw. While [isWaiting]
/// is true for a coin (it is still starting after sign-in) its load waits
/// instead of being dropped, but never longer than [maxWait], so a coin
/// whose start never reports back still gets its addresses read. Once addresses arrive, [watch] keeps them current.
/// [reset] stops every load and watch, for example when the wallet changes.
class PubkeysRetryLoader {
  PubkeysRetryLoader({
    required this.fetch,
    required this.onLoaded,
    this.watch,
    bool Function(String coinId)? isWaiting,
    this.firstDelay = const Duration(seconds: 3),
    this.maxDelay = const Duration(seconds: 30),
    this.fetchTimeout = const Duration(seconds: 60),
    this.waitStep = const Duration(seconds: 1),
    this.maxAttempts = 30,
    this.maxWait = const Duration(seconds: 45),
  }) : isWaiting = isWaiting ?? _never;

  /// The default [isWaiting]: never waits.
  static bool _never(String _) => false;

  /// Reads the addresses of one coin.
  final Future<AssetPubkeys> Function(String coinId) fetch;

  /// Receives addresses that arrived, from a load or from [watch].
  final void Function(String coinId, AssetPubkeys pubkeys) onLoaded;

  /// Optional stream of later changes for one coin.
  final Stream<AssetPubkeys> Function(String coinId)? watch;

  /// True while the load of a coin should wait.
  final bool Function(String coinId) isWaiting;

  /// The longest a load waits on [isWaiting] before it reads anyway.
  final Duration maxWait;

  final Duration firstDelay;
  final Duration maxDelay;
  final Duration fetchTimeout;
  final Duration waitStep;
  final int maxAttempts;

  final Set<String> _loading = <String>{};
  final Map<String, StreamSubscription<AssetPubkeys>> _watchers = {};
  int _generation = 0;
  bool _closed = false;

  /// True while a load for [coinId] is running.
  bool isLoading(String coinId) => _loading.contains(coinId);

  /// True when [coinId] is being kept up to date.
  bool isWatching(String coinId) => _watchers.containsKey(coinId);

  /// The pause before try number [attempt] (0 is the first retry).
  Duration delayFor(int attempt) {
    final ms = firstDelay.inMilliseconds * math.pow(2, attempt);
    return Duration(
      milliseconds: math.min(ms.toInt(), maxDelay.inMilliseconds),
    );
  }

  /// Starts loading [coinId] unless a load is already running.
  void request(String coinId) {
    if (_closed || _loading.contains(coinId)) return;
    _loading.add(coinId);
    unawaited(_run(coinId, _generation));
  }

  /// Loads [coinId]'s addresses: waits while the engine is still busy with
  /// the coin, then tries up to [maxAttempts] times with growing pauses. Stops
  /// when [reset] or [close] started a new generation.
  Future<void> _run(String coinId, int generation) async {
    bool current() => !_closed && generation == _generation;
    try {
      final waitUntil = DateTime.now().add(maxWait);
      for (var attempt = 0; attempt < maxAttempts; attempt++) {
        while (current() &&
            isWaiting(coinId) &&
            DateTime.now().isBefore(waitUntil)) {
          await Future<void>.delayed(waitStep);
        }
        if (!current()) return;
        try {
          final pubkeys = await fetch(coinId).timeout(fetchTimeout);
          if (!current()) return;
          if (pubkeys.keys.isNotEmpty) {
            onLoaded(coinId, pubkeys);
            _startWatch(coinId, generation);
            return;
          }
        } catch (_) {
          // Try again below.
        }
        if (!current()) return;
        await Future<void>.delayed(delayFor(attempt));
      }
    } finally {
      if (generation == _generation) _loading.remove(coinId);
    }
  }

  /// Keeps [coinId]'s addresses up to date through [watch], once per coin.
  void _startWatch(String coinId, int generation) {
    final watchFor = watch;
    if (watchFor == null || _watchers.containsKey(coinId)) return;
    _watchers[coinId] = watchFor(coinId).listen(
      (pubkeys) {
        if (!_closed && generation == _generation && pubkeys.keys.isNotEmpty) {
          onLoaded(coinId, pubkeys);
        }
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
  }

  /// Stops every load and watch. Later requests start fresh.
  Future<void> reset() async {
    _generation++;
    _loading.clear();
    final subs = _watchers.values.toList();
    _watchers.clear();
    for (final sub in subs) {
      await sub.cancel();
    }
  }

  /// Stops for good.
  Future<void> close() async {
    _closed = true;
    await reset();
  }
}
