import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/services/feedback/feedback_service.dart';
import 'package:web_dex/shared/widgets/hidden_without_wallet.dart';
import 'package:web_dex/views/settings/widgets/general_settings/app_version_number.dart';
import 'package:web_dex/views/settings/widgets/settings_menu/settings_logout_button.dart';
import 'package:web_dex/views/common/main_menu/info_links.dart';
import 'package:web_dex/views/settings/widgets/settings_menu/settings_menu_item.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/views/main_layout/widgets/language_picker.dart';

class SettingsMenu extends StatelessWidget {
  const SettingsMenu({
    super.key,
    required this.onMenuSelect,
    required this.selectedMenu,
  });

  final SettingsMenuValue selectedMenu;

  final void Function(SettingsMenuValue) onMenuSelect;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthBlocState>(
      builder: (context, state) {
        final showSecurity = state.currentUser?.wallet.isHW == false;
        // The side menu with Help and info shows on a computer only.
        final noSideMenu = !isDesktop;

        final Set<SettingsMenuValue> menuItems = <SettingsMenuValue>{
          SettingsMenuValue.general,
          if (showSecurity) SettingsMenuValue.security,
          SettingsMenuValue.privacy,
          // Only where there is no side menu (phone and tablet): on a
          // computer the side menu next to this list already has Terms of
          // Service, Report a bug, How it works, Fees and For AI agents.
          // Without a report service Report says so.
          if (noSideMenu) SettingsMenuValue.terms,
          if (noSideMenu) SettingsMenuValue.feedback,
          if (noSideMenu) SettingsMenuValue.help,
          if (noSideMenu) SettingsMenuValue.fees,
          SettingsMenuValue.auDiscount,
          if (noSideMenu) SettingsMenuValue.agents,
        };
        final items = <Widget>[];
        for (final item in menuItems) {
          items.add(_buildItem(item, isMobile, context));
          // AuTrade: on a phone the language is easy to miss inside
          // General, so it also has its own row right under General.
          if (isMobile &&
              item == SettingsMenuValue.general &&
              localeList.length > 1) {
            items.add(const _MobileLanguageItem());
          }
        }
        // AuTrade: on a phone the list scrolls as one, includes llms.txt (it
        // opens in a new tab, as in the desktop side menu), and leaves room
        // at the bottom so the last row is not under the bottom bar.
        if (isMobile) {
          return FocusTraversalGroup(
            child: SingleChildScrollView(
              key: const Key('settings-menu-mobile-scroll'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(18.0),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [...items, const _MobileLlmsItem()],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const HiddenWithoutWallet(child: SettingsLogoutButton()),
                  const AppVersionNumber(),
                  SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom),
                ],
              ),
            ),
          );
        }
        return FocusTraversalGroup(
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(18.0),
                ),
                child: Column(mainAxisSize: MainAxisSize.max, children: items),
              ),
              if (!isMobile) const Spacer(),
              const HiddenWithoutWallet(child: SettingsLogoutButton()),
              if (isMobile) const Spacer(),
              const AppVersionNumber(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildItem(
    SettingsMenuValue menuValue,
    bool isMobile,
    BuildContext context,
  ) {
    if (menuValue == SettingsMenuValue.feedback) {
      return Container(
        constraints: isMobile ? null : const BoxConstraints(maxWidth: 206),
        child: SettingsMenuItem(
          key: Key('settings-menu-item-${menuValue.name}'),
          isSelected: false,
          isMobile: isMobile,
          menu: menuValue,
          onTap: (_) => context.showFeedback(),
          text: menuValue.title,
        ),
      );
    }

    final Widget item = Container(
      constraints: isMobile ? null : const BoxConstraints(maxWidth: 206),
      child: SettingsMenuItem(
        key: Key('settings-menu-item-${menuValue.name}'),
        isSelected: menuValue == selectedMenu,
        isMobile: isMobile,
        menu: menuValue,
        onTap: onMenuSelect,
        text: menuValue.title,
      ),
    );
    if (menuValue == SettingsMenuValue.security) {
      return HiddenWithoutWallet(child: item);
    }
    return item;
  }
}

/// "Choose language" in the phone Settings list, right under General. It
/// shows the current language and opens the same language menu as the
/// picker inside General.
class _MobileLanguageItem extends StatelessWidget {
  const _MobileLanguageItem();

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final muted = Theme.of(context).textTheme.bodySmall?.color;
    return Builder(
      builder: (rowContext) => InkWell(
        key: const Key('settings-menu-item-language'),
        onTap: () => showLanguageMenu(rowContext),
        borderRadius: BorderRadius.circular(18.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Expanded(child: Text(LocaleKeys.auiChooseLanguage.tr())),
              Text(
                languageNativeName(context.locale.languageCode),
                style: TextStyle(color: muted),
              ),
              const SizedBox(width: 8),
              Icon(Icons.language, size: 18, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// llms.txt in the phone Settings list. It is a plain file, so it opens in a
/// new tab and keeps the wallet session open here.
class _MobileLlmsItem extends StatelessWidget {
  const _MobileLlmsItem();

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final muted = Theme.of(context).textTheme.bodySmall?.color;
    return AuTradePageLink(
      key: const Key('settings-menu-item-llms'),
      path: '/llms.txt',
      builder: (context, followLink) => InkWell(
        onTap: followLink,
        borderRadius: BorderRadius.circular(18.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(LocaleKeys.infoLinkLlms.tr()),
              Icon(Icons.open_in_new, size: 18, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
