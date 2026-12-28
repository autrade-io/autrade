// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';

/// The kind of browser, as far as installing AuTrade goes.
enum InstallBrowser {
  /// iPhone or iPad, in any browser: they all add to the Home Screen
  /// through the Share menu.
  ios,

  /// Safari on a Mac: File menu, Add to Dock (Safari 17 and later).
  macSafari,

  /// Any browser on Android or an Android-based system (HarmonyOS up to
  /// version 4, HyperOS and MIUI, Samsung, UC, QQ, Opera, Yandex): the
  /// browser's menu installs the app.
  android,

  /// Chrome, Edge or another Chromium browser on a computer.
  chromiumDesktop,

  /// Anything else: Firefox on a computer, HarmonyOS NEXT, and browsers
  /// that are not known here.
  other,
}

/// What the install item does when pressed.
enum InstallOffer {
  /// Nothing: AuTrade already runs as an installed app.
  none,

  /// The browser's own install dialog (Chrome, Edge or Samsung Internet).
  prompt,

  /// Steps for "Add to Home Screen" on iPhone and iPad.
  iosSteps,

  /// Steps for "Add to Dock" in Safari on a Mac.
  macSteps,

  /// Steps for the browser menu on Android, when no dialog is ready.
  androidMenuSteps,

  /// Steps for the address bar icon or menu on a computer, when no dialog
  /// is ready yet.
  desktopMenuSteps,

  /// AuTrade is installed on this device but opened in an ordinary tab:
  /// open the installed app instead.
  alreadyInstalled,

  /// Any other browser: look in its menu for an install or Home screen
  /// option; without one, AuTrade works in the browser as is.
  genericSteps,
}

/// Reads the browser kind from the JSON that install_app.js gives:
/// userAgent, platform and maxTouchPoints.
InstallBrowser installBrowserFromAgent(String agentJson) {
  var ua = '';
  var platform = '';
  var touch = 0;
  try {
    final m = jsonDecode(agentJson) as Map<String, dynamic>;
    ua = (m['ua'] as String?) ?? '';
    platform = (m['platform'] as String?) ?? '';
    touch = (m['touch'] as num?)?.toInt() ?? 0;
  } catch (_) {
    return InstallBrowser.other;
  }
  if (RegExp('iPad|iPhone|iPod').hasMatch(ua)) return InstallBrowser.ios;
  // An iPad asks for the desktop site and calls itself a Mac with touch.
  if (platform == 'MacIntel' && touch > 1) return InstallBrowser.ios;
  if (ua.contains('Android')) return InstallBrowser.android;
  // HarmonyOS NEXT and other phones that are neither Android nor Apple
  // can carry a Chrome token; they get the general steps, not a
  // computer's address bar steps.
  if (RegExp('OpenHarmony|ArkWeb|Mobile').hasMatch(ua)) {
    return InstallBrowser.other;
  }
  final chromium = RegExp(r'Chrome/|Chromium/|Edg/|OPR/').hasMatch(ua);
  if (ua.contains('Macintosh') &&
      ua.contains('Safari/') &&
      !chromium &&
      !ua.contains('Firefox/')) {
    return InstallBrowser.macSafari;
  }
  if (chromium && !ua.contains('Firefox/')) {
    return InstallBrowser.chromiumDesktop;
  }
  return InstallBrowser.other;
}

/// Decides what the install item does.
InstallOffer installOfferFor({
  required bool standalone,
  required bool promptReady,
  required InstallBrowser browser,
  bool knownInstalled = false,
}) {
  if (standalone) return InstallOffer.none;
  if (promptReady) return InstallOffer.prompt;
  // Chrome and Edge offer no install dialog once the site is installed.
  // On Android and computers the installed app shares the browser's
  // storage, so the mark it leaves there is seen from an ordinary tab.
  if (knownInstalled &&
      (browser == InstallBrowser.android ||
          browser == InstallBrowser.chromiumDesktop)) {
    return InstallOffer.alreadyInstalled;
  }
  switch (browser) {
    case InstallBrowser.ios:
      return InstallOffer.iosSteps;
    case InstallBrowser.macSafari:
      return InstallOffer.macSteps;
    case InstallBrowser.android:
      return InstallOffer.androidMenuSteps;
    case InstallBrowser.chromiumDesktop:
      return InstallOffer.desktopMenuSteps;
    case InstallBrowser.other:
      return InstallOffer.genericSteps;
  }
}

/// Whether to show the short note, right after an install, that removing
/// the app or the browser's data deletes the wallet.
///
/// It shows once on the page where the browser installed the site, and
/// once on the first start of the installed app if the device has not seen
/// it yet. iPhone, iPad and Safari on a Mac keep the installed app's data
/// apart from the browser and already show their own warning.
bool shouldShowInstallNote({
  required bool installedNow,
  required bool standalone,
  required bool noteSeen,
  required bool alreadyShown,
  required InstallBrowser browser,
}) {
  if (alreadyShown) return false;
  if (browser == InstallBrowser.ios || browser == InstallBrowser.macSafari) {
    return false;
  }
  if (installedNow) return true;
  return standalone && !noteSeen;
}
