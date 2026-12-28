import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/version_info/version_info_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/official_build/official_build.dart';
import 'package:url_launcher/link.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/shared/widgets/copied_text.dart';
import 'package:web_dex/views/settings/widgets/general_settings/official_build_line.dart';

/// The version card at the bottom of the settings menu.
class AppVersionNumber extends StatelessWidget {
  const AppVersionNumber({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12),
      child: BlocBuilder<VersionInfoBloc, VersionInfoState>(
        builder: (context, state) {
          if (state is VersionInfoLoaded) return AppVersionCard(state: state);
          if (state is VersionInfoLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is VersionInfoError)
            return Text(
              LocaleKeys.auiErrorWithDetails.tr(args: [state.message]),
            );
          return const SizedBox.shrink();
        },
      ),
    );
  }
}

/// One line with the app version, and a "Technical details" button that
/// shows the build date, commits and bundled coin list, each copyable, for
/// checking a release.
class AppVersionCard extends StatefulWidget {
  const AppVersionCard({
    super.key,
    required this.state,
    this.fetchReleases = fetchOfficialReleases,
  });

  final VersionInfoLoaded state;

  /// Reads the list of official releases (replaced in tests).
  final Future<Set<String>?> Function() fetchReleases;

  @override
  State<AppVersionCard> createState() => _AppVersionCardState();
}

class _AppVersionCardState extends State<AppVersionCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final version = state.appVersion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableText(
          version == null
              ? LocaleKeys.komodoWallet.tr()
              : '${LocaleKeys.komodoWallet.tr()} $version',
          key: const Key('app-version-line'),
          style: _textStyle,
        ),
        const AutradeAttribution(),
        OfficialBuildLine(
          commit: state.commitHash,
          fetch: widget.fetchReleases,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('app-version-details'),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded
                  ? LocaleKeys.auiTechDetailsHide.tr()
                  : LocaleKeys.auiTechDetails.tr(),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ),
        if (_expanded) ..._details(state),
      ],
    );
  }

  List<Widget> _details(VersionInfoLoaded state) => [
    if (state.buildDate != null)
      _MetadataRow(
        label: LocaleKeys.buildDate.tr(),
        value: state.buildDate!,
        truncate: false,
      ),
    if (state.commitHash != null)
      _MetadataRow(label: LocaleKeys.commit.tr(), value: state.commitHash!),
    if (state.apiCommitHash != null)
      _MetadataRow(label: LocaleKeys.api.tr(), value: state.apiCommitHash!),
    const SizedBox(height: 4),
    CoinsCommitInfo(state: state),
  ];
}

class CoinsCommitInfo extends StatelessWidget {
  const CoinsCommitInfo({super.key, required this.state});

  final VersionInfoLoaded state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(LocaleKeys.coinAssets.tr(), style: _textStyle),
        if (state.currentCoinsCommit != null)
          _MetadataRow(
            label: LocaleKeys.bundled.tr(),
            value: state.currentCoinsCommit!,
          ),
        // The coin list ships with the app and is never updated remotely,
        // so a second row only appears if the two ever differ.
        if (state.latestCoinsCommit != null &&
            state.latestCoinsCommit != state.currentCoinsCommit)
          _MetadataRow(
            label: LocaleKeys.updated.tr(),
            value: state.latestCoinsCommit!,
          ),
      ],
    );
  }
}

const _textStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    this.truncate = true,
  });

  final String label;
  final String value;

  /// Shorten long values such as commit hashes in the middle. Short values
  /// such as a date or version are shown whole.
  final bool truncate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      // Label and value stay on one line; the value shrinks if space is short.
      child: Row(
        children: [
          Text('$label:', style: _textStyle, maxLines: 1, softWrap: false),
          const SizedBox(width: 6),
          Flexible(
            child: CopiedTextV2(
              copiedValue: value,
              isTruncated: truncate,
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              textColor: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ],
      ),
    );
  }
}

/// The author attribution that ADDITIONAL-TERMS (GPL-3.0 section 7(b))
/// requires on an About or version screen. The words are shown in the
/// app language (ADDITIONAL-TERMS allows this); [text] is the English
/// original, and the names and links stay as written there. [vision] is
/// the vision line that the same term requires, in English.
class AutradeAttribution extends StatelessWidget {
  const AutradeAttribution({super.key});

  static const String text = 'Based on AuTrade.io and AurumCoin.com';
  static const String vision =
      'AuTrade.io and AurumCoin.com work toward two goals: a gold standard '
      'through crypto, and a place in it for the future AI ecosystem in all '
      'its forms.';
  static const List<(String, String)> links = [
    ('autrade.io', 'https://autrade.io'),
    ('aurumcoin.com', 'https://aurumcoin.com'),
    ('GitHub', 'https://github.com/autrade-io/autrade'),
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final linkStyle = style?.copyWith(
      color: autradeLinkColor(context),
      decoration: TextDecoration.underline,
    );
    return Padding(
      key: const Key('autrade-attribution'),
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(LocaleKeys.auiBasedOn.tr(), style: style),
              for (final (label, url) in links)
                Link(
                  uri: Uri.parse(url),
                  target: LinkTarget.blank,
                  builder: (context, follow) => InkWell(
                    onTap: follow,
                    mouseCursor: SystemMouseCursors.click,
                    child: Text(label, style: linkStyle),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              LocaleKeys.auiVision.tr(),
              key: const Key('autrade-vision'),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}
