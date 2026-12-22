import 'package:flutter/material.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';

/// A short bar beside a menu item that needs the user, for example Settings
/// while the recovery phrase is not backed up. AuTrade gold, so it reads as
/// a reminder and not as an error.
class NeedAttentionMark extends StatelessWidget {
  const NeedAttentionMark(this.needAttention, {Key? key}) : super(key: key);

  final bool needAttention;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: needAttention ? const Key('need-attention-mark') : null,
      width: 4,
      height: 25,
      decoration: BoxDecoration(
        color: needAttention ? autradeGold : Colors.transparent,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
      ),
    );
  }
}
