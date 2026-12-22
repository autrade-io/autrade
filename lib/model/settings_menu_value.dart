import 'package:easy_localization/easy_localization.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

enum SettingsMenuValue {
  general,
  security,
  privacy,
  terms,
  kycPolicy,
  support,
  feedback,
  help,
  fees,
  agents,
  auDiscount,
  none;

  String get title {
    switch (this) {
      case SettingsMenuValue.general:
        return LocaleKeys.settingsMenuGeneral.tr();
      case SettingsMenuValue.security:
        return LocaleKeys.settingsMenuSecurity.tr();
      case SettingsMenuValue.privacy:
        return LocaleKeys.settingsMenuPrivacy.tr();
      case SettingsMenuValue.terms:
        return LocaleKeys.settingsMenuTerms.tr();
      case SettingsMenuValue.kycPolicy:
        return LocaleKeys.settingsMenuKycPolicy.tr();
      case SettingsMenuValue.support:
        return LocaleKeys.support.tr();
      case SettingsMenuValue.feedback:
        return LocaleKeys.auiReportTitle.tr();
      case SettingsMenuValue.help:
        return LocaleKeys.infoLinkHowItWorks.tr();
      case SettingsMenuValue.fees:
        return LocaleKeys.infoLinkFees.tr();
      case SettingsMenuValue.agents:
        return LocaleKeys.infoLinkAgents.tr();
      case SettingsMenuValue.auDiscount:
        return LocaleKeys.auiAuTitle.tr();
      case SettingsMenuValue.none:
        return '';
    }
  }

  String get name {
    switch (this) {
      case SettingsMenuValue.general:
        return 'general';
      case SettingsMenuValue.security:
        return 'security';
      case SettingsMenuValue.privacy:
        return 'privacy';
      case SettingsMenuValue.terms:
        return 'terms';
      case SettingsMenuValue.kycPolicy:
        return 'kyc';
      case SettingsMenuValue.support:
        return 'support';
      case SettingsMenuValue.feedback:
        return 'feedback';
      case SettingsMenuValue.help:
        return 'help';
      case SettingsMenuValue.fees:
        return 'fees';
      case SettingsMenuValue.agents:
        return 'agents';
      case SettingsMenuValue.auDiscount:
        return 'au-discount';
      case SettingsMenuValue.none:
        return 'none';
    }
  }
}
