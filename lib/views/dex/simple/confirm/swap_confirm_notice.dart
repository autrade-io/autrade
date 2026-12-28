// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:app_theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// The points a person has to know before they press Confirm: what is not
/// refunded if the swap fails, and that the app has to stay open until the
/// swap ends. Shown in a box right above the buttons so it is not missed.
class SwapConfirmNotice extends StatelessWidget {
  const SwapConfirmNotice({super.key, required this.lines});

  /// Taker: the exchange fee and network fees are not refunded, and keep
  /// the app open.
  const SwapConfirmNotice.taker({Key? key})
    : this(
        key: key ?? const Key('swap-confirm-notice'),
        lines: const [
          LocaleKeys.costBreakdownFeeNotRefunded,
          LocaleKeys.auiKeepOpenTaker,
        ],
      );

  /// Maker: no exchange fee, but network fees are not refunded, and keep
  /// the app open while the order is open.
  const SwapConfirmNotice.maker({Key? key})
    : this(
        key: key ?? const Key('swap-confirm-notice'),
        lines: const [LocaleKeys.auiMakerConfirmNotice],
      );

  /// Translation keys, one paragraph each.
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final textColor = dexPageColors.activeText;
    final style = TextStyle(fontSize: 12.5, height: 1.4, color: textColor);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, size: 18, color: Colors.amber),
              const SizedBox(width: 8),
              Text(
                LocaleKeys.auiBeforeYouConfirm.tr(),
                style: style.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          for (final line in lines) ...[
            const SizedBox(height: 6),
            Text(line.tr(), style: style),
          ],
        ],
      ),
    );
  }
}
