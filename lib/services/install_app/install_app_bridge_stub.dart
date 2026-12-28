// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
/// Outside a browser there is nothing to install.
class InstallAppBridge {
  const InstallAppBridge();

  bool get promptReady => false;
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

  void markNoteSeen() {}

  Future<String> runPrompt() async => 'unavailable';

  /// Calls [onChange] when the install state changes; returns a function
  /// that stops it.
  void Function() listen(void Function() onChange) => () {};
}
