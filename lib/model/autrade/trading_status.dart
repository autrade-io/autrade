// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:web_dex/model/autrade/dynamic_minimum.dart';

/// Whether this build can trade.
///
/// The bundled engine carries AuTrade's real fee key, so trading is on by
/// default: a preview on real networks with real money. The status banner,
/// fees.json (`trading_status`) and llms.txt all say so, and a test checks
/// that they agree. Build with `--dart-define=AUTRADE_TRADING_ENABLED=false`
/// to turn trading off, for example with an engine built without the fee key
/// (that engine refuses every swap on its own).
const bool autradeTradingEnabled = bool.fromEnvironment(
  'AUTRADE_TRADING_ENABLED',
  defaultValue: true,
);

/// Whether the market-maker (trading) bot is offered. Phase A hides it: its
/// offers go straight to the swap engine and skip the trade minimum, so it
/// cannot be shown, routed to or started, even from an old saved setting.
const bool autradeTradingBotAvailable = false;

/// Machine-readable reason given when trading is off, the same value as
/// `trading_status.reason` in fees.json for such a build.
const String autradeTradingDisabledReason = 'trading_turned_off';

/// The stage of a build with trading on: real networks and real funds, for
/// small amounts. The same value as `trading_status.stage` in fees.json.
const String autradeTradingStage = 'preview_real_funds';

/// The pairs AuTrade offers: BTC and ETH, each against USDC.
const Set<String> autradePairs = {'BTC/USDC', 'ETH/USDC'};

/// True when the two coins form one of [autradePairs]. Coin variants such as
/// `BTC-segwit` or `USDC-ERC20` count as their base coin.
bool isAutradePair(String coinA, String coinB) =>
    autradePairs.contains(pairKey(coinA, coinB));
