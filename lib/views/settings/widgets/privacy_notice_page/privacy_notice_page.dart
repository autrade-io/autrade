import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/legal_documents/legal_document.dart';
import 'package:web_dex/shared/widgets/legal_documents/legal_document_view.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

class PrivacyNoticePage extends StatelessWidget {
  const PrivacyNoticePage({super.key = const Key('privacy-notice-page')});

  @override
  Widget build(BuildContext context) {
    return InfoPageCard(
      title: LocaleKeys.settingsMenuPrivacy.tr(),
      children: const [
        LegalDocumentView(
          document: LegalDocumentType.privacyNotice,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}
