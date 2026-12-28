// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/app_config/app_config.dart' show scaffoldKey;
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/install_app/install_app_bridge.dart';
import 'package:web_dex/services/install_app/install_app_offer.dart';

/// What the install item offers now. It follows the browser: the item shows
/// once Chrome or Edge can install the site, and goes away once it is
/// installed.
class InstallAppController extends ValueNotifier<InstallOffer> {
  InstallAppController({InstallAppBridge bridge = const InstallAppBridge()})
    : _bridge = bridge,
      super(InstallOffer.none) {
    _stop = _bridge.listen(refresh);
    refresh();
  }

  /// The one controller the menu item and the dialogs share.
  static final InstallAppController instance = InstallAppController();

  final InstallAppBridge _bridge;
  late final void Function() _stop;

  bool _noteShown = false;

  /// Reads the browser's install state again and updates [value]. After an
  /// install, shows once that removing the app deletes the wallet.
  void refresh() {
    final browser = installBrowserFromAgent(_bridge.agent);
    final standalone = _bridge.standalone;
    value = installOfferFor(
      standalone: standalone,
      promptReady: _bridge.promptReady,
      browser: browser,
      knownInstalled: _bridge.knownInstalled,
    );
    final installedNow = _bridge.takeInstalled();
    if (shouldShowInstallNote(
      installedNow: installedNow,
      standalone: standalone,
      noteSeen: _bridge.noteSeen,
      alreadyShown: _noteShown,
      browser: browser,
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = scaffoldKey.currentContext;
        if (context != null) _showNote(context);
      });
    }
  }

  /// Shows the note about removing the app, once per device.
  Future<void> _showNote(BuildContext context) async {
    if (_noteShown || !context.mounted) return;
    _noteShown = true;
    _bridge.markNoteSeen();
    await showDialog<void>(
      context: context,
      builder: (_) => const InstallAppDoneDialog(),
    );
  }

  /// Installs through the browser's own dialog when it is ready, or shows
  /// the steps that fit this browser. Never fails: if the dialog cannot be
  /// shown, the steps for the browser menu are shown instead.
  Future<void> run(BuildContext context) async {
    final offer = value;
    if (offer == InstallOffer.none) return;
    if (offer == InstallOffer.prompt) {
      final outcome = await _bridge.runPrompt();
      refresh();
      if (outcome == 'accepted' && context.mounted) {
        await _showNote(context);
        return;
      }
      if (outcome != 'unavailable' || !context.mounted) return;
    }
    if (!context.mounted) return;
    final shown = offer == InstallOffer.prompt
        ? installOfferFor(
            standalone: false,
            promptReady: false,
            browser: installBrowserFromAgent(_bridge.agent),
            knownInstalled: _bridge.knownInstalled,
          )
        : offer;
    await showDialog<void>(
      context: context,
      builder: (_) => InstallAppStepsDialog(offer: shown),
    );
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}

/// "Install app" in the side menu, under Buy / Sell. Hidden when there is
/// nothing to install.
class InstallAppDesktopItem extends StatelessWidget {
  const InstallAppDesktopItem({super.key, this.controller});

  final InstallAppController? controller;

  @override
  Widget build(BuildContext context) {
    final ctl = controller ?? InstallAppController.instance;
    return ValueListenableBuilder<InstallOffer>(
      valueListenable: ctl,
      builder: (context, offer, _) {
        if (offer == InstallOffer.none) return const SizedBox.shrink();
        final style = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: theme.custom.mainMenuItemColor,
        );
        return Container(
          key: const Key('main-menu-install-app'),
          margin: const EdgeInsets.fromLTRB(0, 0, 0, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: Theme.of(context).colorScheme.onSurface,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => ctl.run(context),
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const SizedBox(width: 20),
                    Icon(
                      Icons.install_mobile_outlined,
                      size: 20,
                      color: theme.custom.mainMenuItemColor,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AutoScrollText(
                        text: LocaleKeys.auiInstallMenu.tr(),
                        style: style,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "Install app" in the phone's bottom bar. Hidden when there is nothing to
/// install.
class InstallAppMobileItem extends StatelessWidget {
  const InstallAppMobileItem({super.key, this.controller});

  final InstallAppController? controller;

  @override
  Widget build(BuildContext context) {
    final ctl = controller ?? InstallAppController.instance;
    final navTheme = theme.currentGlobal.bottomNavigationBarTheme;
    return Material(
      key: const Key('main-menu-install-app-mobile'),
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => ctl.run(context),
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Icon(
                  Icons.install_mobile_outlined,
                  size: 24,
                  color: navTheme.unselectedItemColor,
                ),
              ),
              AutoScrollText(
                text: LocaleKeys.auiInstallMenu.tr(),
                style: navTheme.unselectedLabelStyle?.copyWith(
                  color: navTheme.unselectedItemColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The steps to install AuTrade in this browser. On iPhone, iPad and Mac
/// it says plainly that a wallet does not move into the installed app by
/// itself, because there the app keeps its data apart from Safari.
// On Android and computers the installed app shares the browser's data,
// so removing either one removes the wallet with it.
Widget _deleteWarning(Widget Function(String, {Key? key}) note) => note(
  LocaleKeys.auiInstallDeleteWarn.tr(),
  key: const Key('install-app-delete-warning'),
);

/// Shown once right after an install on Android or a computer, where the
/// installed app shares the browser's data.
// Chrome and Edge give no install dialog once AuTrade is installed and show
// "Open in app" instead, so the menu steps say what that means.
Widget _alreadyHint(Widget Function(String, {Key? key}) note) => note(
  LocaleKeys.auiInstallAlreadyHint.tr(),
  key: const Key('install-app-already-hint'),
);

/// Shown after an install: removing the app also deletes the wallet on
/// this device.
class InstallAppDoneDialog extends StatelessWidget {
  const InstallAppDoneDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('install-app-done-dialog'),
      title: Text(LocaleKeys.auiInstallDoneTitle.tr()),
      content: Text(
        LocaleKeys.auiInstallDeleteWarn.tr(),
        key: const Key('install-app-delete-warning'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.auiInstallIosOk.tr()),
        ),
      ],
    );
  }
}

/// The install steps for a browser with no install dialog of its own.
class InstallAppStepsDialog extends StatelessWidget {
  const InstallAppStepsDialog({required this.offer, super.key});

  final InstallOffer offer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    var n = 0;
    Widget step(IconData icon, String text) {
      n++;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(radius: 12, child: Text('$n', style: t.labelMedium)),
            const SizedBox(width: 10),
            Icon(icon, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: t.bodyMedium)),
          ],
        ),
      );
    }

    Widget note(String text, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(text, style: t.bodySmall),
    );

    Widget warning(String text) => Container(
      key: const Key('install-app-warning'),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).colorScheme.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            LocaleKeys.auiInstallIosWarnTitle.tr(),
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(text, style: t.bodyMedium),
        ],
      ),
    );

    late final String title;
    final children = <Widget>[];
    switch (offer) {
      case InstallOffer.iosSteps:
        title = LocaleKeys.auiInstallIosTitle.tr();
        children
          ..add(step(Icons.ios_share, LocaleKeys.auiInstallIosStep1.tr()))
          ..add(
            step(Icons.add_box_outlined, LocaleKeys.auiInstallIosStep2.tr()),
          )
          ..add(
            step(
              Icons.check_circle_outline,
              LocaleKeys.auiInstallIosStep3.tr(),
            ),
          )
          ..add(note(LocaleKeys.auiInstallIosAlt.tr()))
          ..add(warning(LocaleKeys.auiInstallIosWarn.tr()));
      case InstallOffer.macSteps:
        title = LocaleKeys.auiInstallMacTitle.tr();
        children
          ..add(step(Icons.menu_open, LocaleKeys.auiInstallMacStep1.tr()))
          ..add(
            step(
              Icons.check_circle_outline,
              LocaleKeys.auiInstallMacStep2.tr(),
            ),
          )
          ..add(warning(LocaleKeys.auiInstallMacWarn.tr()));
      case InstallOffer.desktopMenuSteps:
      case InstallOffer.prompt:
        title = LocaleKeys.auiInstallMenuTitle.tr();
        children
          ..add(
            step(Icons.install_desktop, LocaleKeys.auiInstallDesktopSteps.tr()),
          )
          ..add(_alreadyHint(note))
          ..add(note(LocaleKeys.auiInstallMenuRetry.tr()))
          ..add(note(LocaleKeys.auiInstallWorksAnyway.tr()))
          ..add(_deleteWarning(note));
      case InstallOffer.androidMenuSteps:
        title = LocaleKeys.auiInstallMenuTitle.tr();
        children
          ..add(step(Icons.more_vert, LocaleKeys.auiInstallAndroidSteps.tr()))
          ..add(_alreadyHint(note))
          ..add(note(LocaleKeys.auiInstallMenuRetry.tr()))
          ..add(note(LocaleKeys.auiInstallWorksAnyway.tr()))
          ..add(_deleteWarning(note));
      case InstallOffer.alreadyInstalled:
        title = LocaleKeys.auiInstallAlreadyTitle.tr();
        children
          ..add(step(Icons.open_in_new, LocaleKeys.auiInstallAlreadyBody.tr()))
          ..add(_deleteWarning(note));
      case InstallOffer.genericSteps:
      case InstallOffer.none:
        title = LocaleKeys.auiInstallMenuTitle.tr();
        children
          ..add(step(Icons.menu, LocaleKeys.auiInstallGenericSteps.tr()))
          ..add(
            note(
              LocaleKeys.auiInstallWorksAnyway.tr(),
              key: const Key('install-app-works-anyway'),
            ),
          );
    }
    return AlertDialog(
      key: Key('install-app-dialog-${offer.name}'),
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.auiInstallIosOk.tr()),
        ),
      ],
    );
  }
}
