import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/settings/widgets/security_settings/change_password_section.dart';
import 'package:web_dex/views/settings/widgets/security_settings/legacy_migration_cleanup_plate.dart';
import 'package:web_dex/views/settings/widgets/security_settings/plate_seed_backup.dart';
import 'package:web_dex/views/settings/widgets/security_settings/plate_private_key_backup.dart';

class SecuritySettingsMainPage extends StatelessWidget {
  const SecuritySettingsMainPage({
    super.key,
    required this.onViewSeedPressed,
    required this.onViewPrivateKeysPressed,
  });

  final Function(BuildContext context) onViewSeedPressed;
  final Function(BuildContext context) onViewPrivateKeysPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LegacyMigrationCleanupPlate(),
        // AuTrade: the wallet lives only in this browser.
        InfoNote(
          key: const Key('security-browser-note'),
          text: LocaleKeys.auiSeedBrowserNote.tr(),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: PlateSeedBackup(onViewSeedPressed: onViewSeedPressed),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: PlatePrivateKeyBackup(
            onViewPrivateKeysPressed: onViewPrivateKeysPressed,
          ),
        ),
        const SizedBox(height: 12),
        // The Unban Pubkeys action is too technical for regular users, so it
        // is not shown here. UnbanPubkeysPlate is kept for a later
        // advanced-settings screen.
        const ChangePasswordSection(),
      ],
    );
  }
}
