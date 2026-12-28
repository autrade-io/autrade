// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// One line of a vision step's checklist: its text and whether it is done.
class AuRoadmapItem {
  const AuRoadmapItem(this.textKey, {this.done = false});

  /// Translation key of the line.
  final String textKey;

  /// Shown with a ticked box when true.
  final bool done;
}

/// The checklists under the three vision steps on the opening page, in
/// order. To change the roadmap, edit this list (and add any new text to all
/// 8 translation files); set `done: true` when a line is live.
const List<List<AuRoadmapItem>> auRoadmap = [
  [
    AuRoadmapItem(LocaleKeys.auiRoadmapWallet, done: true),
    AuRoadmapItem(LocaleKeys.auiRoadmapSwaps, done: true),
    AuRoadmapItem(LocaleKeys.auiRoadmapAuFee, done: true),
    AuRoadmapItem(LocaleKeys.auiRoadmapWebApps, done: true),
    AuRoadmapItem(LocaleKeys.auiRoadmapGuides, done: true),
    // Ticks itself in a build with Bitcoin turned on.
    AuRoadmapItem(LocaleKeys.auiRoadmapBtc, done: autradeBtcEnabled),
  ],
  [
    AuRoadmapItem(LocaleKeys.auiRoadmapGetAu),
    AuRoadmapItem(LocaleKeys.auiRoadmapAuTrading),
    AuRoadmapItem(LocaleKeys.auiRoadmapFiat),
    AuRoadmapItem(LocaleKeys.auiRoadmapNativeApps),
    AuRoadmapItem(LocaleKeys.auiRoadmapMoreCoins),
  ],
  [
    AuRoadmapItem(LocaleKeys.auiRoadmapGold),
    AuRoadmapItem(LocaleKeys.auiRoadmapAgents),
  ],
];
