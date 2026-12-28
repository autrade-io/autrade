// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// The sites that serve the official AuTrade web app.
const Set<String> autradeOfficialHosts = {'autrade.io', 'www.autrade.io'};

/// Our own test site and a local preview.
const Set<String> autradeTestHosts = {
  'test.autrade.io',
  'autrade-test.pages.dev',
  'localhost',
  '127.0.0.1',
};

/// The list of official releases, published on autrade.io only.
const String autradeReleasesUrl = 'https://autrade.io/releases.json';

/// What the version card says about this copy of the app.
enum OfficialBuildStatus {
  /// Served from autrade.io and its commit is a published release.
  official,

  /// Our test site or a local preview.
  testSite,

  /// Served from autrade.io, but its commit is not on the list.
  unlisted,

  /// Served from a site that is not autrade.io: a copy.
  copy,

  /// The list could not be read.
  unknown,
}

/// Decides the status. [host] is the page's host on the web and null in a
/// native app. [listed] is null when the list could not be read.
OfficialBuildStatus officialBuildStatus({
  required String? host,
  required String? commit,
  required Set<String>? listed,
}) {
  if (host != null) {
    final h = host.toLowerCase();
    if (autradeTestHosts.contains(h) || h.endsWith('.autrade-test.pages.dev')) {
      return OfficialBuildStatus.testSite;
    }
    if (!autradeOfficialHosts.contains(h)) return OfficialBuildStatus.copy;
  }
  if (listed == null || commit == null || commit.length < 7) {
    return OfficialBuildStatus.unknown;
  }
  final c = commit.toLowerCase();
  final found = listed.any((l) => l.startsWith(c) || c.startsWith(l));
  return found ? OfficialBuildStatus.official : OfficialBuildStatus.unlisted;
}

/// Reads the commits from releases.json:
/// `{"releases": [{"commit": "<40 hex>", "version": "...", "date": "..."}]}`.
/// Entries without a hex commit of at least 7 characters are ignored.
Set<String> parseReleases(String body) {
  final data = jsonDecode(body);
  final out = <String>{};
  if (data is! Map || data['releases'] is! List) return out;
  final hex = RegExp(r'^[0-9a-f]{7,40}$');
  for (final r in data['releases'] as List) {
    if (r is! Map) continue;
    final c = r['commit'];
    if (c is String && hex.hasMatch(c.toLowerCase())) out.add(c.toLowerCase());
  }
  return out;
}

/// Fetches the list; null when it can't be read.
Future<Set<String>?> fetchOfficialReleases({http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(Uri.parse(autradeReleasesUrl))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    return parseReleases(res.body);
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
