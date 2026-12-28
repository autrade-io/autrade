// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/widgets.dart';

/// Material marks these icons to flip in right-to-left languages, but they
/// have no direction: a question mark or a note should look the same in
/// Hebrew and Arabic as in English. Arrows, back/forward and send keep
/// Material's mirroring.
abstract final class UnmirroredIcons {
  /// Same glyph as Icons.help_outline, without mirroring.
  static const IconData helpOutline = IconData(
    0xe30b,
    fontFamily: 'MaterialIcons',
  );

  /// Same glyph as Icons.note, without mirroring.
  static const IconData note = IconData(0xe449, fontFamily: 'MaterialIcons');
}
