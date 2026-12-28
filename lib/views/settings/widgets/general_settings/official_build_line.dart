// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/official_build/official_build.dart';

/// One line on the version card: is this the official AuTrade build?
class OfficialBuildLine extends StatefulWidget {
  const OfficialBuildLine({
    super.key,
    required this.commit,
    this.host,
    this.fetch = fetchOfficialReleases,
  });

  final String? commit;

  /// The page's host; taken from the page on the web when not given.
  final String? host;
  final Future<Set<String>?> Function() fetch;

  @override
  State<OfficialBuildLine> createState() => _OfficialBuildLineState();
}

/// Loads the official-build status once and shows it.
class _OfficialBuildLineState extends State<OfficialBuildLine> {
  OfficialBuildStatus? _status;

  /// The site's host: the one given, or the page's own on the web.
  String? get _host => widget.host ?? (kIsWeb ? Uri.base.host : null);

  @override
  void initState() {
    super.initState();
    final first = officialBuildStatus(
      host: _host,
      commit: widget.commit,
      listed: const {},
    );
    // Only an autrade.io page (or a native app) needs the list.
    if (first == OfficialBuildStatus.copy ||
        first == OfficialBuildStatus.testSite) {
      _status = first;
    } else {
      widget.fetch().then((listed) {
        if (!mounted) return;
        setState(
          () => _status = officialBuildStatus(
            host: _host,
            commit: widget.commit,
            listed: listed,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (String text, Color? color, IconData icon) = switch (status) {
      OfficialBuildStatus.official => (
        LocaleKeys.auiOfficialBuild.tr(),
        dark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32),
        Icons.verified_outlined,
      ),
      OfficialBuildStatus.copy => (
        LocaleKeys.auiOfficialCopy.tr(),
        Theme.of(context).colorScheme.error,
        Icons.warning_amber_rounded,
      ),
      OfficialBuildStatus.testSite => (
        LocaleKeys.auiOfficialTest.tr(),
        null,
        Icons.science_outlined,
      ),
      OfficialBuildStatus.unlisted => (
        LocaleKeys.auiOfficialUnlisted.tr(),
        null,
        Icons.info_outline,
      ),
      OfficialBuildStatus.unknown => (
        LocaleKeys.auiOfficialUnknown.tr(),
        null,
        Icons.info_outline,
      ),
    };
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600);
    return Padding(
      key: Key('official-build-${status.name}'),
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color ?? style?.color),
          const SizedBox(width: 4),
          Flexible(child: Text(text, style: style)),
        ],
      ),
    );
  }
}
