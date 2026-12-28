// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

/// Redraws every widget below it once when the app language changes.
///
/// Many widgets read their text with `.tr()` in `build` but do not watch
/// the language, so after a switch they kept the old language until the
/// page was reloaded (for example "Connect wallet" and "Technical details"
/// stayed in Hebrew after switching to English). This widget marks the
/// whole tree for a rebuild after a switch, so every text is read again in
/// the new language. Widget state (forms, scroll, open dialogs) is kept.
class LocaleRebuilder extends StatefulWidget {
  const LocaleRebuilder({required this.child, super.key});

  final Widget child;

  @override
  State<LocaleRebuilder> createState() => _LocaleRebuilderState();
}

/// Rebuilds everything below when the language changes.
class _LocaleRebuilderState extends State<LocaleRebuilder> {
  String? _shownLocale;

  @override
  Widget build(BuildContext context) {
    final locale = EasyLocalization.of(context)?.locale.toLanguageTag();
    if (_shownLocale != null && locale != _shownLocale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) rebuildAllBelow(context);
      });
    }
    _shownLocale = locale;
    return widget.child;
  }
}

/// Marks every element below [context] as needing a rebuild.
void rebuildAllBelow(BuildContext context) {
  /// Marks [element] and all below it.
  void mark(Element element) {
    element.markNeedsBuild();
    element.visitChildren(mark);
  }

  (context as Element).visitChildren(mark);
}
