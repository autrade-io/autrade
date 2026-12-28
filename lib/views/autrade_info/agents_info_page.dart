// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// "For AI agents" inside the app. Agents cannot read the app's canvas, so
/// this screen points to the plain files they read: llms.txt, fees.json,
/// relay-keys.json and the static page at /agents/.
class AgentsInfoPage extends StatelessWidget {
  const AgentsInfoPage({super.key = const Key('autrade-agents-page')});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return InfoPageCard(
      title: LocaleKeys.infoLinkAgents.tr(),
      children: [
        const AuKeyResourcesRow(),
        SelectableText(LocaleKeys.auiAgentsIntro.tr()),
        const SizedBox(height: 8),
        SelectableText(
          LocaleKeys.auiAuOptionalNote.tr(),
          key: const Key('au-optional-note'),
        ),
        const SizedBox(height: 12),
        InfoNote(text: LocaleKeys.auiPreviewNote.tr()),
        InfoSection(
          title: LocaleKeys.auiAgentsReadTitle.tr(),
          paragraphs: [LocaleKeys.auiAgentsRead1.tr()],
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoFileLink(label: '/llms.txt', path: '/llms.txt'),
              InfoFileLink(label: '/fees/fees.json', path: '/fees/fees.json'),
              InfoFileLink(
                label: '/fees/relay-keys.json',
                path: '/fees/relay-keys.json',
              ),
              InfoFileLink(label: '/agents/', path: '/agents/'),
            ],
          ),
        ),
        InfoSection(
          title: LocaleKeys.auiAgentsAssetsTitle.tr(),
          bullets: [
            LocaleKeys.auiAgentsAssets1.tr(),
            LocaleKeys.auiAgentsAssets2.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiAgentsMinTitle.tr(),
          paragraphs: [
            LocaleKeys.auiAgentsMin1.tr(),
            LocaleKeys.auiAgentsMin2.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiAgentsConnectTitle.tr(),
          bullets: [
            LocaleKeys.auiAgentsConnect1.tr(),
            LocaleKeys.auiAgentsConnect2.tr(),
            LocaleKeys.auiAgentsConnect3.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiAgentsPrivacyTitle.tr(),
          paragraphs: [LocaleKeys.auiAgentsPrivacy1.tr()],
        ),
        const InfoFullPageLink(path: '/agents/'),
      ],
    );
  }
}
