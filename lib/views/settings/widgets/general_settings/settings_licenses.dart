// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/app_config/package_information.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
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
              showLicensePage(
                context: context,
                applicationName: 'AuTrade',
                applicationVersion: packageInformation.packageVersion,
              );
            },
          ),
        ],
      ),
    );
  }
}
