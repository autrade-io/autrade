enum LegalDocumentType {
  eula,
  termsOfService,
  privacyNotice,
  kycDueDiligencePolicy;

  String get title {
    switch (this) {
      case LegalDocumentType.eula:
        return 'End User License Agreement (EULA)';
      case LegalDocumentType.termsOfService:
        return 'Terms of Service';
      case LegalDocumentType.privacyNotice:
        return 'Privacy Notice';
      case LegalDocumentType.kycDueDiligencePolicy:
        return 'KYC and Due Diligence Policy';
    }
  }

  String get assetPath {
    switch (this) {
      case LegalDocumentType.eula:
        return 'assets/legal/eula.md';
      case LegalDocumentType.termsOfService:
        return 'assets/legal/terms-of-service.md';
      case LegalDocumentType.privacyNotice:
        return 'assets/legal/privacy-notice.md';
      case LegalDocumentType.kycDueDiligencePolicy:
        return 'assets/legal/kyc-due-diligence-policy.md';
    }
  }

  /// The languages with a translation of this document, besides English.
  /// The Terms of Service and the Privacy Notice are translated; the English
  /// text stays the binding one.
  static const translatedLanguages = {'ar', 'de', 'es', 'fr', 'he', 'ru', 'zh'};

  bool get isTranslated =>
      this == LegalDocumentType.termsOfService ||
      this == LegalDocumentType.privacyNotice;

  /// The bundled file for [languageCode], or the English file when this
  /// document has no translation in that language.
  String assetPathFor(String? languageCode) {
    if (!isTranslated || languageCode == null) return assetPath;
    if (!translatedLanguages.contains(languageCode)) return assetPath;
    final name = assetPath.substring(assetPath.lastIndexOf('/') + 1);
    return 'assets/legal/$languageCode/$name';
  }

  String get githubPath {
    switch (this) {
      case LegalDocumentType.eula:
        return 'assets/legal/eula.md';
      case LegalDocumentType.termsOfService:
        return 'assets/legal/terms-of-service.md';
      case LegalDocumentType.privacyNotice:
        return 'assets/legal/privacy-notice.md';
      case LegalDocumentType.kycDueDiligencePolicy:
        return 'assets/legal/kyc-due-diligence-policy.md';
    }
  }

  String get cacheKey {
    switch (this) {
      case LegalDocumentType.eula:
        return 'legal_document_eula';
      case LegalDocumentType.termsOfService:
        return 'legal_document_terms_of_service';
      case LegalDocumentType.privacyNotice:
        return 'legal_document_privacy_notice';
      case LegalDocumentType.kycDueDiligencePolicy:
        return 'legal_document_kyc_due_diligence_policy';
    }
  }
}

enum LegalDocumentSource { bundledAsset, cachedRemote, remote }

class LegalDocumentContent {
  const LegalDocumentContent({
    required this.markdown,
    required this.source,
    this.sha,
    this.fetchedAt,
  });

  final String markdown;
  final LegalDocumentSource source;
  final String? sha;
  final DateTime? fetchedAt;
}
