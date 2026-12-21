import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';

class FrontPlate extends StatelessWidget {
  const FrontPlate({required this.child, this.shadowEnabled = false});

  final Widget child;
  final bool shadowEnabled;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(18);
    // AuTrade: a raised panel (the coin and offer pickers) is solid, with a
    // thin gold border and a clear shadow, so it stands out from the form.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
      spreadRadius: 0,
      blurRadius: 24,
      offset: const Offset(0, 8),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
      width: double.infinity,
      decoration: BoxDecoration(
        color: shadowEnabled
            ? (isDark ? const Color(0xFF1E2430) : Colors.white)
            : dexPageColors.frontPlateInner,
        borderRadius: borderRadius,
        border: shadowEnabled
            ? Border.all(
                color: autradeHeadingColor(context).withValues(alpha: 0.8),
                width: 1.2,
              )
            : null,
        boxShadow: shadowEnabled ? [shadow] : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: child,
      ),
    );
  }
}
