// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// True when the browser can show its install dialog now.
@JS('autradeInstallReady')
external JSBoolean _ready();

/// True when the page runs as an installed app.
@JS('autradeInstallStandalone')
external JSBoolean _standalone();

/// The browser's userAgent, platform and touch points, as JSON.
@JS('autradeInstallAgent')
external JSString _agent();

/// True when this device is known to have AuTrade installed.
@JS('autradeInstallKnown')
external JSBoolean _known();

/// True once after the browser installed the site; reading clears it.
@JS('autradeInstallTakeInstalled')
external JSBoolean _takeInstalled();

/// True when this device was already told that removing the app deletes the wallet.
@JS('autradeInstallNoteSeen')
external JSBoolean _noteSeen();

/// Records that the note about removing the app was shown.
@JS('autradeInstallMarkNoteSeen')
external void _markNoteSeen();

/// Shows the browser's install dialog; answers accepted, dismissed or unavailable.
@JS('autradeInstallRun')
external JSPromise<JSString> _run();

/// Talks to web/services/install_app/install_app.js. Each call returns a
/// safe answer when the script is missing.
class InstallAppBridge {
  const InstallAppBridge();

  /// True when the browser can show its install dialog now.
  bool get promptReady => _safe(() => _ready().toDart);

  /// True when the page runs as an installed app.
  bool get standalone => _safe(() => _standalone().toDart);

  /// userAgent, platform and maxTouchPoints of the browser, as JSON.
  String get agent {
    try {
      return _agent().toDart;
    } catch (_) {
      return '{}';
    }
  }

  /// True when this device is known to have AuTrade installed.
  bool get knownInstalled => _safe(() => _known().toDart);

  /// True once after the browser has installed the site.
  bool takeInstalled() => _safe(() => _takeInstalled().toDart);

  /// A missing script counts as seen, so the note is never forced on.
  bool get noteSeen {
    try {
      return _noteSeen().toDart;
    } catch (_) {
      return true;
    }
  }

  /// Records that the note about removing the app was shown.
  void markNoteSeen() {
    try {
      _markNoteSeen();
    } catch (_) {}
  }

  /// Shows the browser's install dialog: accepted, dismissed or unavailable.
  Future<String> runPrompt() async {
    try {
      return (await _run().toDart).toDart;
    } catch (_) {
      return 'unavailable';
    }
  }

  /// Calls [onChange] when the install state changes; returns a function
  /// that stops it.
  void Function() listen(void Function() onChange) {
    final handler = ((web.Event _) => onChange()).toJS;
    web.window.addEventListener('autrade-install-change', handler);
    return () =>
        web.window.removeEventListener('autrade-install-change', handler);
  }

  /// Runs [read], and answers false when the script is missing.
  static bool _safe(bool Function() read) {
    try {
      return read();
    } catch (_) {
      return false;
    }
  }
}
