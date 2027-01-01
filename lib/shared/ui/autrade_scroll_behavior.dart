// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';

/// The app's scroll behavior: Flutter's own, with room for the gold
/// scrollbar.
///
/// On a desktop browser Flutter draws a scrollbar over the edge of every
/// vertical list. In a narrow window the pages' cards reach that edge, so the
/// gold bar sat on top of them (the left edge in Hebrew and Arabic). This
/// keeps a gap of [barGap] on the bar's side (the end edge) wherever Flutter
/// adds a bar. Phones get no bar from Flutter and so no gap.
class AuTradeScrollBehavior extends MaterialScrollBehavior {
  const AuTradeScrollBehavior();

  /// Space kept free for the bar: the 6px bar and some clear room beside
  /// it, so the cards' gold frames do not touch it.
  static const double barGap = 16;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final bar = super.buildScrollbar(context, child, details);
    // No bar here (phones), or a sideways list: nothing to make room for.
    if (identical(bar, child)) return bar;
    if (axisDirectionToAxis(details.direction) != Axis.vertical) return bar;
    return super.buildScrollbar(
      context,
      Padding(
        padding: const EdgeInsetsDirectional.only(end: barGap),
        child: child,
      ),
      details,
    );
  }
}
