// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:komodo_ui/komodo_ui.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// Name and ticker of each coin that can be listed as "coming soon".
const Map<String, (String, String)> _comingSoonNames = {
  autradeBtcCoinId: ('Bitcoin', 'BTC'),
};

/// True when [searchPhrase] is empty or matches a coming-soon coin's name or
/// ticker, so the row follows the wallet search like the other rows.
bool comingSoonRowMatches(String abbr, String searchPhrase) {
  final phrase = searchPhrase.trim().toLowerCase();
  if (phrase.isEmpty) return true;
  final names = _comingSoonNames[abbr];
  if (names == null) return false;
  return names.$1.toLowerCase().contains(phrase) ||
      names.$2.toLowerCase().contains(phrase);
}

/// A wallet row for a coin that is listed but not switched on yet. It has no
/// balance, address or actions, only the coin's name and "Coming soon".
class ComingSoonCoinRow extends StatelessWidget {
  const ComingSoonCoinRow({required this.abbr, super.key});

  final String abbr;

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final names = _comingSoonNames[abbr] ?? (abbr, abbr);
    return Material(
      key: Key('coming-soon-coin-row-${abbr.toLowerCase()}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.dividerColor, width: 1),
      ),
      color: theme.cardTheme.color,
      clipBehavior: Clip.hardEdge,
      type: MaterialType.card,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Opacity(
              opacity: 0.6,
              child: AssetIcon.ofTicker(names.$2, size: 34),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    names.$1,
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    names.$2,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              LocaleKeys.auiCoinComingSoon.tr(),
              key: const Key('coming-soon-label'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line under a coin picker that says which coins are coming soon.
/// Shows nothing when every coin is on.
class ComingSoonCoinsNote extends StatelessWidget {
  const ComingSoonCoinsNote({super.key});

  @override
  Widget build(BuildContext context) {
    if (autradeComingSoonCoins.isEmpty) return const SizedBox.shrink();
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        LocaleKeys.auiComingSoonCoinsNote.tr(),
        key: const Key('coming-soon-coins-note'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
