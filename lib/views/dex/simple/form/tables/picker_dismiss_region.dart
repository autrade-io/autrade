// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Closes an open coin or order picker when the user taps anywhere outside
/// it or presses Escape, so the list never stays on top of the rate and fee
/// rows by accident.
class PickerDismissRegion extends StatelessWidget {
  const PickerDismissRegion({
    super.key,
    required this.onDismiss,
    required this.child,
  });

  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      onTapOutside: (_) => onDismiss(),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): onDismiss},
        child: Focus(autofocus: true, child: child),
      ),
    );
  }
}
