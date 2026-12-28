// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/app_config/package_information.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/settings/widgets/common/settings_section.dart';

/// The notices that the licenses of the code AuTrade builds on require it to
/// keep, shown on the licenses screen next to every package's own license.
const _legalNotices = <(String, String)>[
  ('AuTrade', 'assets/legal/AUTRADE-NOTICE.txt'),
  ('AuTrade (additional terms)', 'assets/legal/AUTRADE-ADDITIONAL-TERMS.txt'),
  ('AuTrade (GPL-3.0)', 'assets/legal/GPL-3.0.txt'),
  ('Copyright notices', 'assets/legal/COPYRIGHT.txt'),
  (
    'Swap engine (third-party licenses)',
    'assets/legal/SWAP-ENGINE-THIRDPARTY-LICENSES.txt',
  ),
];

bool _registered = false;

/// Adds the notices above to the licenses screen. Safe to call more than once.
void registerAutradeLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    for (final (name, path) in _legalNotices) {
      final text = await rootBundle.loadString(path);
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}

/// Settings row that opens the open-source licenses screen.
class SettingsLicenses extends StatelessWidget {
  const SettingsLicenses({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return SettingsSection(
      title: LocaleKeys.auiLicensesTitle.tr(),
      child: Row(
        children: [
          UiPrimaryButton(
            key: const Key('settings-licenses-button'),
            width: 200,
            height: 36,
            text: LocaleKeys.auiLicensesOpen.tr(),
            onPressed: () {
              registerAutradeLicenses();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AutradeLicensesPage(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The open-source licenses screen in the site's look: the AuTrade logo and
/// gold line at the top, a back button, and the copyright line. The list of
/// licenses itself is Flutter's, as the licenses require.
class AutradeLicensesPage extends StatelessWidget {
  const AutradeLicensesPage({super.key});

  /// Shown under the version.
  // Kept left to right (U+2066 to U+2069), so Hebrew and Arabic screens do
  // not move the copyright sign to the end.
  static const String legalese =
      '\u2066\u00A9 2027 AuTrade.io \u00B7 GPL-3.0\u2069';

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final scheme = base.colorScheme;
    // The colour of the page's own text: the app's onSurface is too light
    // for the top bar's title and back arrow.
    final ink =
        base.textTheme.bodyLarge?.color ??
        (base.brightness == Brightness.dark ? Colors.white : autradeCharcoal);
    return Theme(
      data: base.copyWith(
        colorScheme: scheme.copyWith(primary: autradeGold),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: scheme.surface,
          foregroundColor: ink,
          iconTheme: IconThemeData(color: ink),
          actionsIconTheme: IconThemeData(color: ink),
          titleTextStyle: base.textTheme.titleLarge?.copyWith(
            color: ink,
            fontWeight: FontWeight.w600,
          ),
          elevation: 0,
          shape: const Border(bottom: BorderSide(color: autradeGold, width: 2)),
        ),
      ),
      child: LicensePage(
        key: const Key('autrade-licenses-page'),
        applicationName: 'AuTrade',
        applicationVersion: packageInformation.packageVersion,
        applicationIcon: const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: AuTradeLogo(height: 48),
        ),
        applicationLegalese: legalese,
      ),
    );
  }
}
