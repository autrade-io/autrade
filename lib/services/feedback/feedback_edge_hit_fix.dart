// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Side margin that the feedback package keeps around the app, also while no
/// report is open (feedback 3.2.0, `FeedbackWidget.padding`).
const double feedbackSideMargin = 8;

/// AuTrade: the bug report package (BetterFeedback) lays the app out inside an
/// 8 px margin on the left and the right, and draws it full width over that
/// margin. So a press in the outer 8 px on either side reached nothing: in a
/// narrow window the gold page scrollbar sits exactly there and could not be
/// dragged or clicked, and in Hebrew or Arabic the same holds on the left.
///
/// This widget goes around BetterFeedback and hands such a press to the app
/// as if it were just inside the margin. The widgets that take the press still
/// read the true pointer position, so the scrollbar thumb is found where it is
/// drawn. Presses anywhere else are not changed.
class FeedbackEdgeHitFix extends SingleChildRenderObjectWidget {
  const FeedbackEdgeHitFix({
    super.key,
    this.margin = feedbackSideMargin,
    super.child,
  });

  /// Width of the band at each side that the package leaves without hits.
  final double margin;

  @override
  RenderFeedbackEdgeHitFix createRenderObject(BuildContext context) =>
      RenderFeedbackEdgeHitFix(margin);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderFeedbackEdgeHitFix renderObject,
  ) {
    renderObject.margin = margin;
  }
}

/// Render object of [FeedbackEdgeHitFix].
class RenderFeedbackEdgeHitFix extends RenderProxyBox {
  RenderFeedbackEdgeHitFix(this.margin);

  /// Width of the band at each side that is moved inward for hit testing.
  double margin;

  /// The point used to find what is under a press at [position]: the same
  /// point, or the nearest point just inside the side margin.
  Offset hitPoint(Offset position) {
    final double inner = margin + 0.5;
    if (size.width <= inner * 2) return position;
    final double x = position.dx.clamp(inner, size.width - inner).toDouble();
    return Offset(x, position.dy);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    return super.hitTest(result, position: hitPoint(position));
  }
}
