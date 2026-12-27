import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

const String mmRpcVersion = '2.0';
// issue https://github.com/flutter/flutter/issues/19462#issuecomment-478284020
final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
const double maxScreenWidth = 1273;
const double mainLayoutPadding = 29;
const double appBarHeight = 70;
const int scaleOnInfinitePrecision = 20; // ETH has 18 decimals, so use more
const String allWalletsStorageKey = 'all-wallets';
/// The coin a new swap form starts with: Bitcoin, or Ethereum while Bitcoin
/// is coming soon.
const String defaultDexCoin = autradeBtcEnabled ? 'BTC-segwit' : 'ETH';
const String trezorWalletNamePrefix = 'my trezor';
// Languages in picker order. English stays first: it is the default and
// the fallback for any missing string. Hebrew stays last. Add a new locale
// between them, together with its file in assets/translations and its
// native name in kLanguageNativeNames.
const List<Locale> localeList = [
  Locale('en'),
  Locale('es'),
  Locale('fr'),
  Locale('de'),
  Locale('ru'),
  Locale('zh'),
  Locale('ar'),
  Locale('he'),
];
const String assetsPath = 'assets';

/// The AU balance relay that checks AU holdings for the 0.05% fee tier,
/// run by AuTrade at relay.autrade.io (tools/au-relay). Set
/// AUTRADE_RELAY_URL at build time to use another relay, for example one on
/// this computer (http://127.0.0.1:8787) for testing.
const String autradeRelayUrl = String.fromEnvironment(
  'AUTRADE_RELAY_URL',
  defaultValue: 'https://relay.autrade.io',
);

/// The one-time AU sale (0.001 AU for 0.001 BTC, once per user). It is
/// closed until it is turned on at the service; the app only shows what the
/// service says. Empty by default: the app then asks no service and shows
/// the offer as not open yet. Set AUTRADE_SALE_URL at build time to the
/// public sale service, or to the local demo (http://127.0.0.1:8788,
/// tools/au-sale, npm run demo) for a build that runs on this computer.
const String autradeSaleUrl = String.fromEnvironment('AUTRADE_SALE_URL');

/// How many AuTrade wallets one AU address can vouch for in 24 hours.
/// Must match the relay's limit.
const int auVouchLimitPerDay = 3;
const String coinsAssetsPath = 'packages/komodo_defi_framework/assets';

/// Public AuTrade website. Features that are not built yet link to this
/// site's coming-soon page instead of a third-party service.
const String autradeWebsiteUrl = 'https://autrade.io';
final Uri comingSoonUrl = Uri.parse(autradeWebsiteUrl);

// AuTrade has no support chat yet; both links open the public website.
final Uri discordSupportChannelUrl = Uri.parse(autradeWebsiteUrl);
final Uri discordInviteUrl = Uri.parse(autradeWebsiteUrl);

/// Const to define if Bitrefill integration is enabled in the app.
const bool isBitrefillIntegrationEnabled = false;

/// Const to define whether to show trading warning dialogs and notices.
/// This can be used to control the display of trading-related warnings
/// throughout the application.
///
///! You are solely responsible for any losses/damage that may occur due to
///! compliance issues, bugs, or other unforeseen circumstances. Komodo
///! Platform and its legal entities do not condone the use of this app for
///! trading purposes where it is not legally compliant.
const bool kShowTradingWarning = false;

/// Controls whether the HD mode warning banner is shown on the wallet page.
/// TODO: Replace this static flag with conditional visibility once we can
/// determine whether the wallet has previously been used in legacy mode.
const bool kShowHdWalletWarningBanner = false;

const Duration kPerformanceLogInterval = Duration(minutes: 1);

/// Enable debug logging for electrum connections and RPC methods.
/// When enabled, logs detailed information about:
/// - Electrum server connections and connection counts
/// - RPC method calls with durations and responses
/// - Coin activation events and polling mechanisms
/// - Balance and price update polling
const bool kDebugElectrumLogs = true;

/// Temporary failure simulation toggles for testing UI/flows.
/// Guarded by kDebugMode in calling sites.
const bool kSimulateBestOrdersFailure = false;
const double kSimulatedBestOrdersFailureRate = 0.5; // 50%

// This information is here because it is not contextual and is branded.
// Names of their own are not localized. Also, the application is initialized before
// the localization package is initialized.
String get appTitle => 'AuTrade | Non-Custodial Wallet & DEX';
String get appShortTitle => 'AuTrade';

Map<String, int> priorityCoinsAbbrMap = {
  // Top 10 cryptocurrencies by market cap (as of current data)
  // Rank 1: Bitcoin (~$2.21 trillion)
  'BTC': 100,
  'BTC-segwit': 100,

  // Rank 2: Ethereum (~$335 billion)
  'ETH': 90,

  // Rank 3: Tether (~$159 billion)
  'USDT': 80,
  'USDT-ERC20': 80,
  'USDT-PLG20': 80,
  'USDT-BEP20': 80,
  'USDT-TRC20': 80,

  // Rank 4: XRP (~$145 billion)
  'XRP': 70,

  // Rank 5: BNB (~$93 billion)
  'BNB': 60,

  // Rank 6: Solana (~$84 billion)
  'SOL': 50,

  // Rank 7: USD Coin (~$63 billion)
  'USDC': 40,
  'USDC-ERC20': 40,
  'USDC-PLG20': 40,
  'USDC-BEP20': 40,

  // Rank 8: TRON (~$27.5 billion)
  'TRX': 30,

  // Rank 9: Dogecoin (~$27.1 billion)
  'DOGE': 20,

  // Rank 10: Cardano (~$22.3 billion)
  'ADA': 10,

  // Additional coins with higher than default priority
  'LTC-segwit': 5, // Litecoin (popular)
  'LTC': 5,

  // All other coins get default priority (0)
};

/// Priority ticker symbols for unauthenticated users' asset list.
/// These coins will appear first in the order specified here, before other coins.
/// Order matters: coins are displayed in the order they appear in this list.
const List<String> unauthenticatedUserPriorityTickers = ['BTC', 'ETH', 'USDC'];

/// List of coins that are excluded from the list of coins displayed on the
/// coin lists (e.g. wallet page, coin selection dropdowns, etc.)
/// TODO: remove this list once zhltc and NFTs are fully supported in the SDK
const Set<String> excludedAssetList = {
  'ADEXBSCT',
  'ADEXBSC',
  'BRC',
  'WID',
  'EPC',
  'CFUN',
  'ENT',
  'PLY',
  'ILNSW-PLG20',
  'FENIX',
  'AWR',
  'BOT',
  'SMTF-v2',
  'SFUSD',

  // NFT v2 coins will be
  // used in the background, so users do not need to see them.
  'NFT_ETH',
  'NFT_AVAX',
  'NFT_BNB',
  'NFT_FTM',
  'NFT_MATIC',
};

/// Some coins returned by the Banxa API are returning errors when attempting
/// to create an order. This is a temporary workaround to filter out those coins
/// until the issue is resolved.
const banxaUnsupportedCoinsList = [
  'APE', // chain not configured for APE
  'AVAX', // avax & bep20 - invalid wallet address error
  'DOT', // bep20 - invalid wallet address error
  'FIL', // bep20 - invalid wallet address error
  'ONE', // invalid wallet address error (one**** (native) format expected)
  'TON', // erc20 - invalid wallet address error
  'TRX', // bep20 - invalid wallet address error
  'XML', // invalid wallet address error
];

const rampUnsupportedCoinsList = [
  'ONE', // invalid wallet address error (one**** format expected)
];

// Assets in wallet-only mode on app level,
// global wallet-only assets are defined in coins config files.
const List<String> appWalletOnlyAssetList = [
  'BET',
  'BOTS',
  'CRYPTO',
  'DEX',
  'HODL',
  'JUMBLR',
  'MGW',
  'MSHARK',
  'PANGEA',
  'REVS',
  'SUPERNET',
];

/// The one switch for Bitcoin. While it is off, BTC is not switched on in any
/// wallet, is left out of trading, and shows as "coming soon". Turn it on once
/// the project's own Electrum server answers, either here or at build time
/// with --dart-define=AUTRADE_BTC_ENABLED=true.
const bool autradeBtcEnabled = bool.fromEnvironment('AUTRADE_BTC_ENABLED');

/// Config id of the app's Bitcoin coin.
const String autradeBtcCoinId = 'BTC-segwit';

/// Coins shown as "coming soon": listed, never switched on, not tradable.
List<String> get autradeComingSoonCoins =>
    autradeBtcEnabled ? const <String>[] : const <String>[autradeBtcCoinId];

/// True for a coin that is listed as "coming soon" and must not be used yet.
bool isAutradeComingSoon(String abbr) => autradeComingSoonCoins.contains(abbr);

/// Coins that are enabled by default on restore from seed or registration.
/// This will not affect existing wallets.
/// Reduced to minimize initial connections and resource usage.
List<String> get enabledByDefaultCoins => const <String>[
  autradeBtcCoinId,
  'ETH',
  'USDC-ERC20',
].where((abbr) => !isAutradeComingSoon(abbr)).toList();

/// AuTrade's coins are always on: the user cannot turn them off, and there is
/// no page to add others.
bool isAutradeCoreCoin(String abbr) => enabledByDefaultCoins.contains(abbr);

const String logsDbName = 'logs';
const String appFolder = 'AuTradeWallet';

Future<String> get applicationDocumentsDirectory async => kIsWeb
    ? appFolder
    : '${(await getApplicationDocumentsDirectory()).path}/$appFolder';
