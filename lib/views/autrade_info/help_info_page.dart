// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// "How AuTrade works" inside the app. The same text is at /help/.
class HelpInfoPage extends StatelessWidget {
  const HelpInfoPage({super.key = const Key('autrade-help-page')});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return InfoPageCard(
      title: LocaleKeys.infoLinkHowItWorks.tr(),
      children: [
        SelectableText(LocaleKeys.auiHelpIntro.tr()),
        const SizedBox(height: 8),
        // AuTrade: say openly what it is built on; it builds trust.
        SelectableText(
          LocaleKeys.auiHelpOpenSource.tr(),
          key: const Key('help-open-source'),
        ),
        const SizedBox(height: 12),
        InfoNote(text: LocaleKeys.auiPreviewNote.tr()),
        InfoSection(
          title: LocaleKeys.auiHelpWalletTitle.tr(),
          bullets: [
            LocaleKeys.auiHelpWallet1.tr(),
            LocaleKeys.auiHelpWallet2.tr(),
            LocaleKeys.auiHelpWallet3.tr(),
            LocaleKeys.auiHelpWallet4.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiHelpBookTitle.tr(),
          bullets: [
            LocaleKeys.auiHelpBook1.tr(),
            LocaleKeys.auiHelpBook2.tr(),
            LocaleKeys.auiHelpBook3.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiHelpSwapTitle.tr(),
          bullets: [
            LocaleKeys.auiHelpSwap1.tr(),
            LocaleKeys.auiHelpSwap2.tr(),
            LocaleKeys.auiHelpSwap3.tr(),
            LocaleKeys.auiHelpSwap4.tr(),
            LocaleKeys.auiHelpSwap5.tr(),
          ],
        ),
        InfoSection(
          title: LocaleKeys.auiHelpFeesTitle.tr(),
          paragraphs: [LocaleKeys.auiHelpFees1.tr()],
        ),
        InfoSection(
          title: LocaleKeys.auiHelpAgentsTitle.tr(),
          paragraphs: [LocaleKeys.auiHelpAgents1.tr()],
        ),
        const InfoFullPageLink(path: '/help/'),
      ],
    );
  }
}
