import 'package:web_dex/router/parsers/base_route_parser.dart';
import 'package:web_dex/router/routes.dart';

class _SettingsRouteParser implements BaseRouteParser {
  const _SettingsRouteParser();

  @override
  AppRoutePath getRoutePath(Uri uri) {
    if (uri.pathSegments.length < 2) {
      return SettingsRoutePath.root();
    }

    if (uri.pathSegments[1] == 'general') {
      return SettingsRoutePath.general();
    }

    if (uri.pathSegments[1] == 'security') {
      return SettingsRoutePath.security();
    }

    if (uri.pathSegments[1] == 'privacy') {
      return SettingsRoutePath.privacy();
    }

    if (uri.pathSegments[1] == 'kyc') {
      return SettingsRoutePath.kyc();
    }

    // AuTrade info screens inside the app. The static pages with the same
    // content stay at /help/, /fees/ and /agents/ for agents and crawlers.
    if (uri.pathSegments[1] == 'terms') {
      return SettingsRoutePath.terms();
    }

    if (uri.pathSegments[1] == 'help') {
      return SettingsRoutePath.help();
    }

    if (uri.pathSegments[1] == 'fees') {
      return SettingsRoutePath.fees();
    }

    if (uri.pathSegments[1] == 'agents') {
      return SettingsRoutePath.agents();
    }

    if (uri.pathSegments[1] == 'au-discount') {
      return SettingsRoutePath.auDiscount();
    }

    // TODO: Remove since the feedback is now handled by `BetterFeedback`
    if (uri.pathSegments[1] == 'feedback') {
      return SettingsRoutePath.feedback();
    }

    return SettingsRoutePath.root();
  }
}

const settingsRouteParser = _SettingsRouteParser();
