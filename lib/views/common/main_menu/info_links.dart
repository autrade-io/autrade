import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/utils/utils.dart';

/// Links to the static AuTrade pages that are served next to the app:
/// the help page, the fee rules, the page for AI agents and llms.txt.
/// Each one opens in a new tab so the wallet session stays open.
class InfoLinks extends StatelessWidget {
  const InfoLinks({super.key, this.textColor, this.showTitle = false});

  final Color? textColor;
  final bool showTitle;

  static const List<(String, String, String)> links = [
    ('info-link-help', '/help/', LocaleKeys.infoLinkHowItWorks),
    ('info-link-fees', '/fees/', LocaleKeys.infoLinkFees),
    ('info-link-agents', '/agents/', LocaleKeys.infoLinkAgents),
    ('info-link-llms', '/llms.txt', LocaleKeys.infoLinkLlms),
  ];

  @override
  Widget build(BuildContext context) {
    final Color color = textColor ?? Theme.of(context).colorScheme.primary;
    final TextStyle style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: color,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              LocaleKeys.infoLinksTitle.tr(),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        Wrap(
          spacing: 4,
          runSpacing: 0,
          children: [
            for (final (key, path, label) in links)
              TextButton(
                key: Key(key),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => launchURLString(path, inSeparateTab: true),
                child: Text(label.tr(), style: style),
              ),
          ],
        ),
      ],
    );
  }
}
