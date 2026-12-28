// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:web_dex/model/swap.dart';
import 'package:web_dex/shared/utils/window/window.dart';

/// Browsers show their own fixed text in the leave warning, so this message
/// is only a fallback for the few that still read it.
const String swapLeaveWarningMessage =
    'A swap is in progress. Closing this tab stops it.';

/// Asks the browser to warn before the tab closes only while a swap runs.
///
/// With no swap running, closing or reloading the tab loses nothing, so no
/// warning shows. [active] also drives the in-app line that asks to keep the
/// tab open.
class SwapLeaveGuard {
  SwapLeaveGuard._();

  /// True while at least one swap of the open wallet is unfinished.
  static final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  static StreamSubscription<List<Swap>>? _subscription;

  /// Turns the browser warning on or off. Replaced in tests.
  @visibleForTesting
  static void Function(bool on) applyWarning = _applyBrowserWarning;

  /// True when any of [swaps] has not finished (neither its last success
  /// step nor an error has happened yet).
  static bool anyActive(Iterable<Swap> swaps) =>
      swaps.any((swap) => !swap.isCompleted);

  /// Follows [swaps], the open wallet's swap list as the trading bloc
  /// publishes it. A later call replaces the earlier stream.
  static void watch(Stream<List<Swap>> swaps) {
    _subscription?.cancel();
    _subscription = swaps.listen(update);
  }

  /// Sets [active] from [swaps] and turns the browser warning on or off
  /// when that changes.
  static void update(Iterable<Swap> swaps) {
    final bool on = anyActive(swaps);
    if (on == active.value) return;
    active.value = on;
    applyWarning(on);
  }

  /// Stops following the swap list and turns the warning off.
  @visibleForTesting
  static Future<void> reset() async {
    await _subscription?.cancel();
    _subscription = null;
    if (active.value) applyWarning(false);
    active.value = false;
  }

  /// Turns the browser's leave-page warning on or off (web only).
  static void _applyBrowserWarning(bool on) {
    if (!kIsWeb) return;
    setLeaveWarning(on, swapLeaveWarningMessage);
  }
}
