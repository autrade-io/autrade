RegExp numberRegExp = RegExp('^\$|^(0|([1-9][0-9]{0,12}))([.,]{1}[0-9]{0,8})?');
RegExp emailRegex = RegExp(
  r'^[a-zA-Z0-9.!#$%&*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$',
);
const int decimalRange = 8;

const int _activationPollingIntervalMs = int.fromEnvironment(
  'ACTIVATION_POLLING_INTERVAL_MS',
  defaultValue: 2000,
);
const Duration kActivationPollingInterval = Duration(
  milliseconds: _activationPollingIntervalMs,
);

// stored app preferences
const String storedSettingsKey = '_atomicDexStoredSettings';
// New settings key to avoid breaking older versions reading the legacy key
const String storedSettingsKeyV2 = 'komodo_wallet_settings_v2';
const String storedAnalyticsSettingsKey = 'analytics_settings';
const String storedMarketMakerSettingsKey = 'market_maker_settings';
const String lastLoggedInWalletKey = 'last_logged_in_wallet';
const String hdWalletModePreferenceKey = 'wallet_hd_mode_preference';
const String defaultFiatPreferenceKey = 'default_fiat_preference_v1';

// anchor: protocols support
// AuTrade: the Gleec-run history proxy is not used. ETH and ERC-20
// history is off and links to the block explorer instead.
const String ercTxHistoryUrl = '';

const String txByHashUrl = '$ercTxHistoryUrl/v2/transactions_by_hash';

const int feedbackMaxLength = 1000;
const int contactDetailsMaxLength = 100;
// Maximum allowed length for passwords across the app
// TODO: Mirror this limit in the SDK validation and any backend API constraints
const int passwordMaxLength = 128;
const String maskedBalanceText = '****';

/// Shown when balance or fiat value is unavailable (e.g. still loading).
const String kBalancePlaceholder = '--';
final RegExp discordUsernameRegex = RegExp(r'^[a-zA-Z0-9._]{2,32}$');
final RegExp telegramUsernameRegex = RegExp(r'^[a-zA-Z0-9_]{5,32}$');
final RegExp matrixIdRegex = RegExp(
  r'^@[a-zA-Z0-9._=-]+:[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
);

const int millisecondsIn24H = 86400000;

const bool isTestMode = bool.fromEnvironment(
  'testing_mode',
  defaultValue: false,
);

// Analytics & CI environment configuration
// These values are provided via --dart-define at build/run time in CI and app builds
const bool isCiEnvironment = bool.fromEnvironment('CI', defaultValue: false);

/// When true, providers should not send analytics (used in CI/tests or privacy-first builds)
const bool analyticsDisabled = bool.fromEnvironment(
  'ANALYTICS_DISABLED',
  defaultValue: false,
);

// AuTrade: NFTs are not offered, and the Gleec-run NFT proxies are not used.
const String moralisProxyUrl = '';
const String nftAntiSpamUrl = '';
