import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Width of the swap card on a wide screen.
const double autradeSwapFormWidth = 600;

/// Width of the order book next to the swap card.
const double autradeOrderbookWidth = 360;

const double _gap = 24;

/// Places the swap card and the order book as one centered group: side by
/// side when the screen is wide enough, otherwise the order book goes below
/// the card in one centered column.
class DexFormColumns extends StatelessWidget {
  const DexFormColumns({
    super.key,
    required this.form,
    required this.orderbook,
    required this.formScrollController,
    required this.orderbookScrollController,
    required this.formScrollKey,
    this.formScrollbar,
  });

  /// The card, with any overlay tables stacked on it.
  final Widget form;
  final Widget orderbook;
  final ScrollController formScrollController;
  final ScrollController orderbookScrollController;
  final Key formScrollKey;

  /// Wraps the card's scroll view, for a custom scrollbar.
  final Widget Function(Widget child)? formScrollbar;

  static bool isSideBySide(double width) =>
      width >= autradeSwapFormWidth + _gap + autradeOrderbookWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wrap = formScrollbar ?? (Widget child) => child;
        if (!isSideBySide(constraints.maxWidth)) {
          final width = math.min(autradeSwapFormWidth, constraints.maxWidth);
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: wrap(
                SingleChildScrollView(
                  key: formScrollKey,
                  controller: formScrollController,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [form, const SizedBox(height: 22), orderbook],
                  ),
                ),
              ),
            ),
          );
        }
        return Align(
          alignment: Alignment.topCenter,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: autradeSwapFormWidth,
                child: wrap(
                  SingleChildScrollView(
                    key: formScrollKey,
                    controller: formScrollController,
                    child: form,
                  ),
                ),
              ),
              const SizedBox(width: _gap),
              SizedBox(
                width: autradeOrderbookWidth,
                child: SingleChildScrollView(
                  controller: orderbookScrollController,
                  child: orderbook,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
