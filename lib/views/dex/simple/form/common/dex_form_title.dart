import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';

class DexFormTitle extends StatelessWidget {
  const DexFormTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final titleStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: dexPageColors.activeText,
    );

    return Text(title, style: titleStyle);
  }
}
