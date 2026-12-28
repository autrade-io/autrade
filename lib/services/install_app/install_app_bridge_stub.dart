// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
/// Outside a browser there is nothing to install.
class InstallAppBridge {
  const InstallAppBridge();

  /// True when the browser can show its install dialog now.
  bool get promptReady => false;

  /// True when the page runs as an installed app.
  bool get standalone => false;

  /// userAgent, platform and maxTouchPoints of the browser, as JSON.
  String get agent => '{}';

  /// True when this device is known to have AuTrade installed.
  bool get knownInstalled => false;

  /// True once after the browser has installed the site.
  bool takeInstalled() => false;

  /// True when this device was already told that removing the app
  /// deletes the wallet.
  bool get noteSeen => true;

  /// Records that the note about removing the app was shown.
  void markNoteSeen() {}

  /// Shows the browser's install dialog: accepted, dismissed or unavailable.
  Future<String> runPrompt() async => 'unavailable';

  /// Calls [onChange] when the install state changes; returns a function
  /// that stops it.
  void Function() listen(void Function() onChange) => () {};
}
