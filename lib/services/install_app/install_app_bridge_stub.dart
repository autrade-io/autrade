/// Outside a browser there is nothing to install.
class InstallAppBridge {
  const InstallAppBridge();

  bool get promptReady => false;
  bool get standalone => false;

  /// userAgent, platform and maxTouchPoints of the browser, as JSON.
  String get agent => '{}';

  Future<String> runPrompt() async => 'unavailable';

  /// Calls [onChange] when the install state changes; returns a function
  /// that stops it.
  void Function() listen(void Function() onChange) => () {};
}
