// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Width for a button so its [label] fits on one line in any language: the
/// label's measured width plus [padding] (both sides together), never less
/// than [min]. Fixed button widths cut longer translations, such as Spanish
/// "Copia de seguridad" or Russian "Конвертировать".
///
/// [style] defaults to the theme's labelLarge; the text direction and text
/// scale come from [context].
double fitLabelWidth(
  BuildContext context,
  String label, {
  TextStyle? style,
  double padding = 40,
  double min = 0,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: style ?? Theme.of(context).textTheme.labelLarge,
    ),
    maxLines: 1,
    textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
    textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
  )..layout();
  final width = painter.width.ceilToDouble() + padding;
  painter.dispose();
  return math.max(min, width);
}
