// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/legal_documents/legal_document.dart';
import 'package:web_dex/shared/widgets/legal_documents/legal_document_view.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// The Terms of Service as a screen inside the app, at /settings/terms.
/// The same text is at /terms/ as a static page.
class TermsOfServicePage extends StatelessWidget {
  const TermsOfServicePage({super.key = const Key('terms-of-service-page')});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return InfoPageCard(
      title: LocaleKeys.settingsMenuTerms.tr(),
      children: const [
        LegalDocumentView(
          document: LegalDocumentType.termsOfService,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}
