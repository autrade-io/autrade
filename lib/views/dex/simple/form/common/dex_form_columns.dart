// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

/// Width of the swap card on a wide screen.
const double autradeSwapFormWidth = 600;

/// Width of the order book next to the swap card.
const double autradeOrderbookWidth = 360;

/// Smallest card and order book widths that still sit side by side. A
/// screen between the narrow and the full widths shrinks both, so the order
/// book stays in view on common laptop screens.
const double autradeSwapFormMinWidth = 460;

/// Smallest order book width beside the swap card.
const double autradeOrderbookMinWidth = 300;

/// Space between the swap card and the order book.
const double _gap = 24;

/// Width from which both columns have their full size.
const double _fullWidth = autradeSwapFormWidth + _gap + autradeOrderbookWidth;

/// Width below which the two columns no longer sit side by side.
const double _minWidth =
    autradeSwapFormMinWidth + _gap + autradeOrderbookMinWidth;

/// Gives a swap confirmation a bounded height inside the page scroll, since
/// it scrolls on its own.
class BoundedConfirmation extends StatelessWidget {
  const BoundedConfirmation({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    // AuTrade: the room left under the top bar and above the bottom menu, so
    // the whole confirmation, buttons included, fits in the window once the
    // page is scrolled to it.
    final double topBar = isMobile ? 0 : appBarHeight;
    final double bottomMenu = isDesktop ? 0 : 80;
    final double room = height - topBar - bottomMenu - 32;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: math.max(420, room)),
      child: child,
    );
  }
}

/// Places the swap card and the order book as one centered group: side by
/// side when the screen is wide enough, otherwise the order book goes below
/// the card in one centered column.
class DexFormColumns extends StatefulWidget {
  const DexFormColumns({
    super.key,
    required this.form,
    required this.orderbook,
    required this.formScrollController,
    required this.orderbookScrollController,
    required this.formScrollKey,
    this.formScrollbar,
    this.marketStrip,
  });

  /// The card, with any overlay tables stacked on it.
  final Widget form;
  final Widget orderbook;
  final ScrollController formScrollController;
  final ScrollController orderbookScrollController;
  final Key formScrollKey;

  /// Shown above the card and the order book, across both (AuTrade market
  /// strip). Optional.
  final Widget? marketStrip;

  /// Kept for callers; the page now scrolls as one, so it is not used.
  final Widget Function(Widget child)? formScrollbar;

  /// True when [width] is wide enough for the form and order book side by side.
  static bool isSideBySide(double width) => width >= _minWidth;

  /// Card and order book widths for a side-by-side [width]: full size from
  /// 984 px, then both shrink in step down to 460 and 300.
  static (double form, double orderbook) sideBySideWidths(double width) {
    if (width >= _fullWidth) {
      return (autradeSwapFormWidth, autradeOrderbookWidth);
    }
    final t = ((width - _minWidth) / (_fullWidth - _minWidth)).clamp(0.0, 1.0);
    final book =
        autradeOrderbookMinWidth +
        (autradeOrderbookWidth - autradeOrderbookMinWidth) * t;
    return (width - _gap - book, book);
  }

  @override
  State<DexFormColumns> createState() => _DexFormColumnsState();
}

/// Lays out the swap card and the order book for the width at hand.
class _DexFormColumnsState extends State<DexFormColumns> {
  final GlobalKey _orderbookKey = GlobalKey();

  /// Scrolls the order book into view (used on narrow screens).
  void _showOrderbook() {
    final target = _orderbookKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final form = widget.form;
    final orderbook = widget.orderbook;
    final formScrollKey = widget.formScrollKey;
    final strip = widget.marketStrip;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!DexFormColumns.isSideBySide(constraints.maxWidth)) {
          final width = math.min(autradeSwapFormWidth, constraints.maxWidth);
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: KeyedSubtree(
                key: formScrollKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (strip != null) ...[strip, const SizedBox(height: 12)],
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        key: const Key('show-orderbook-link'),
                        onPressed: _showOrderbook,
                        icon: const Icon(Icons.south, size: 16),
                        label: Text(LocaleKeys.auiShowOrderBook.tr()),
                      ),
                    ),
                    form,
                    const SizedBox(height: 22),
                    KeyedSubtree(key: _orderbookKey, child: orderbook),
                  ],
                ),
              ),
            ),
          );
        }
        final (formWidth, bookWidth) = DexFormColumns.sideBySideWidths(
          constraints.maxWidth,
        );
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: formWidth,
              child: KeyedSubtree(key: formScrollKey, child: form),
            ),
            const SizedBox(width: _gap),
            SizedBox(width: bookWidth, child: orderbook),
          ],
        );
        return Align(
          alignment: Alignment.topCenter,
          child: strip == null
              ? row
              : SizedBox(
                  width: formWidth + _gap + bookWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [strip, const SizedBox(height: 16), row],
                  ),
                ),
        );
      },
    );
  }
}
