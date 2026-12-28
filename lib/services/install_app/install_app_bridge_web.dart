// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('autradeInstallReady')
external JSBoolean _ready();

@JS('autradeInstallStandalone')
external JSBoolean _standalone();

@JS('autradeInstallAgent')
external JSString _agent();

@JS('autradeInstallKnown')
external JSBoolean _known();

@JS('autradeInstallTakeInstalled')
external JSBoolean _takeInstalled();

@JS('autradeInstallNoteSeen')
external JSBoolean _noteSeen();

@JS('autradeInstallMarkNoteSeen')
external void _markNoteSeen();

@JS('autradeInstallRun')
external JSPromise<JSString> _run();

/// Talks to web/services/install_app/install_app.js. Each call returns a
/// safe answer when the script is missing.
class InstallAppBridge {
  const InstallAppBridge();

  bool get promptReady => _safe(() => _ready().toDart);
  bool get standalone => _safe(() => _standalone().toDart);
  String get agent {
    try {
      return _agent().toDart;
    } catch (_) {
      return '{}';
    }
  }

  bool get knownInstalled => _safe(() => _known().toDart);

  bool takeInstalled() => _safe(() => _takeInstalled().toDart);

  /// A missing script counts as seen, so the note is never forced on.
  bool get noteSeen {
    try {
      return _noteSeen().toDart;
    } catch (_) {
      return true;
    }
  }

  void markNoteSeen() {
    try {
      _markNoteSeen();
    } catch (_) {}
  }

  Future<String> runPrompt() async {
    try {
      return (await _run().toDart).toDart;
    } catch (_) {
      return 'unavailable';
    }
  }

  void Function() listen(void Function() onChange) {
    final handler = ((web.Event _) => onChange()).toJS;
    web.window.addEventListener('autrade-install-change', handler);
    return () =>
        web.window.removeEventListener('autrade-install-change', handler);
  }

  static bool _safe(bool Function() read) {
    try {
      return read();
    } catch (_) {
      return false;
    }
  }
}
