import 'package:web_dex/blocs/update_bloc.dart';

const AppUpdateService appUpdateService = AppUpdateService();

/// AuTrade has no update server yet. The web app is always served at its
/// latest version, so this check makes no network call and reports nothing.
class AppUpdateService {
  const AppUpdateService();

  Future<UpdateVersionInfo?> getUpdateInfo() async => null;
}
