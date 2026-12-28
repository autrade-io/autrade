// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/main_menu_value.dart';
import 'package:web_dex/views/common/main_menu/main_menu_desktop_item.dart';

String _read(String path) => File(path).readAsStringSync();

/// Narrow colored boxes (6 px or less) inside [finder]: what a side bar is.
Iterable<BoxDecoration> _narrowBars(WidgetTester tester, Finder finder) sync* {
  for (final e
      in find
          .descendant(of: finder, matching: find.byType(Container))
          .evaluate()) {
    final w = e.widget as Container;
    final size = e.size;
    final d = w.decoration;
    if (size != null &&
        size.width > 0 &&
        size.width <= 6 &&
        d is BoxDecoration &&
        d.color != null &&
        d.color!.a > 0) {
      yield d;
    }
  }
}

void testMenuNoBar() {
  group('side menu has no bar beside the open item', () {
    test('the source has no active bar and no reminder bar', () {
      final item = _read(
        'lib/views/common/main_menu/main_menu_desktop_item.dart',
      );
      expect(item.contains('menu-active-bar'), isFalse);
      expect(item.contains('NeedAttentionMark'), isFalse);
      expect(item.contains('AnimatedContainer'), isFalse);
      expect(
        _read(
          'lib/views/common/main_menu/main_menu_desktop.dart',
        ).contains('needAttention'),
        isFalse,
      );
      expect(
        File('lib/shared/widgets/need_attention_mark.dart').existsSync(),
        isFalse,
      );
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('open item: background only, no bar (${mode.name})', (
        tester,
      ) async {
        theme.mode = mode;
        Widget item(MainMenuValue m, bool selected) => DesktopMenuDesktopItem(
          key: Key('item-${m.name}'),
          menu: m,
          isSelected: selected,
          onTap: (_) {},
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: mode == ThemeMode.light
                ? theme.global.light
                : theme.global.dark,
            home: Scaffold(
              body: SizedBox(
                width: 260,
                child: Column(
                  children: [
                    item(MainMenuValue.wallet, true),
                    item(MainMenuValue.settings, false),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final open = find.byKey(const Key('item-wallet'));
        final closed = find.byKey(const Key('item-settings'));
        expect(_narrowBars(tester, open), isEmpty);
        expect(_narrowBars(tester, closed), isEmpty);

        Color? bg(Finder f) =>
            (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: f,
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration?)
                ?.color;
        expect(bg(open), theme.custom.selectedMenuBackgroundColor);
        expect(bg(closed), isNot(theme.custom.selectedMenuBackgroundColor));
        theme.mode = ThemeMode.dark;
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  });
}
