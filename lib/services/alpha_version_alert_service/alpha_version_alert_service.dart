import 'package:flutter/material.dart';
import 'package:web_dex/app_config/package_information.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/dispatchers/popup_dispatcher.dart';
import 'package:web_dex/services/storage/base_storage.dart';
import 'package:web_dex/services/storage/get_storage.dart';
import 'package:web_dex/shared/widgets/alpha_version_warning.dart';

final _serviceStorageKey =
    'alpha_alert_v2_shown_${packageInformation.packageVersion}';

class AlphaVersionWarningService {
  AlphaVersionWarningService() : _storage = getStorage();

  final BaseStorage _storage;

  /// AuTrade: true once the notice is up in this page load. The main layout
  /// can be built twice on a first visit, and each build asked for the
  /// notice, so the user had to press Accept twice.
  static bool _openInThisLoad = false;

  /// Shows the first-visit notice, unless it was accepted before or is
  /// already open.
  Future<void> run() async {
    if (_openInThisLoad) return;
    _openInThisLoad = true;
    final isShown = await _checkShowingMessageEarlier();
    if (isShown) return;

    PopupDispatcher(
      barrierDismissible: false,
      maxWidth: 320,
      contentPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 26)
          : const EdgeInsets.all(40.0),
      popupContent: AlphaVersionWarning(onAccept: _onAccept),
    ).show();
  }

  Future<bool> _checkShowingMessageEarlier() async {
    return await _storage.read(_serviceStorageKey) ?? false;
  }

  Future<void> _onAccept() async {
    await _storage.write(_serviceStorageKey, true);
  }
}
