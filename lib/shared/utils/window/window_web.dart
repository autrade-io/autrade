import 'dart:js_interop';

import 'package:web/web.dart' as web;

String getOriginUrl() {
  return web.window.location.origin;
}

void showMessageBeforeUnload(String message) {
  web.window.onbeforeunload = (web.BeforeUnloadEvent event) {
    event
      ..preventDefault()
      ..returnValue = message;
  }.toJS;
}

/// Turns the browser's leave warning on ([on]) or off. Off clears the
/// handler, so closing or reloading the tab asks nothing.
void setLeaveWarning(bool on, String message) {
  if (!on) {
    web.window.onbeforeunload = null;
    return;
  }
  showMessageBeforeUnload(message);
}
