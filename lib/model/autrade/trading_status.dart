import 'package:web_dex/model/autrade/dynamic_minimum.dart';

/// Whether this build can trade.
///
/// Phase A builds ship with a placeholder fee key, so the swap engine refuses
/// every swap. The status banner, fees.json (`trading_status`) and llms.txt
/// all say so. Set `--dart-define=AUTRADE_TRADING_ENABLED=true` only for a
/// build whose engine has the real fee key.
const bool autradeTradingEnabled = bool.fromEnvironment(
  'AUTRADE_TRADING_ENABLED',
);

/// Whether the market-maker (trading) bot is offered. Phase A hides it: its
/// offers go straight to the swap engine and skip the trade minimum, so it
/// cannot be shown, routed to or started, even from an old saved setting.
const bool autradeTradingBotAvailable = false;

/// Machine-readable reason, the same value as `trading_status.reason` in
/// fees.json.
const String autradeTradingDisabledReason = 'fee_address_not_set';

/// The pairs AuTrade offers: BTC and ETH, each against USDC.
const Set<String> autradePairs = {'BTC/USDC', 'ETH/USDC'};

/// True when the two coins form one of [autradePairs]. Coin variants such as
/// `BTC-segwit` or `USDC-ERC20` count as their base coin.
bool isAutradePair(String coinA, String coinB) =>
    autradePairs.contains(pairKey(coinA, coinB));
