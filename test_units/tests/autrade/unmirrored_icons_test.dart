// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/shared/ui/unmirrored_icons.dart';

void testUnmirroredIcons() {
  group('UnmirroredIcons', () {
    test('keep the Material glyph but do not flip in RTL', () {
      expect(
        UnmirroredIcons.helpOutline.codePoint,
        Icons.help_outline.codePoint,
      );
      expect(UnmirroredIcons.note.codePoint, Icons.note.codePoint);
      expect(Icons.help_outline.matchTextDirection, isTrue);
      expect(UnmirroredIcons.helpOutline.matchTextDirection, isFalse);
      expect(UnmirroredIcons.note.matchTextDirection, isFalse);
    });
  });
}
