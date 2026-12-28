// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/widgets.dart';

/// Shows an address, transaction id, hash or other code left to right in
/// every language. In Hebrew and Arabic the app lays text out right to left,
/// and a code split into parts, or next to other text, can then be shown
/// with its parts swapped, which makes an address look like another one.
class LtrValue extends StatelessWidget {
  const LtrValue({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Directionality(textDirection: TextDirection.ltr, child: child);
  }
}

/// [value] wrapped so that it reads left to right inside a sentence, even
/// in a right-to-left language. For display only, never for copying.
String ltrIsolate(String value) => '\u2066$value\u2069';
