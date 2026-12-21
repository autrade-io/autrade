import 'package:app_theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/views/dex/simple/form/common/wallet_connected.dart';

class DexSmallButton extends StatelessWidget {
  const DexSmallButton(this.text, this.onTap);

  final String text;
  final Function(BuildContext)? onTap;

  /// Exact, Max and Half work on the wallet's balance, so they are greyed
  /// out and do nothing until a wallet is connected.
  @override
  Widget build(BuildContext context) {
    return WalletConnectedBuilder(
      builder: (context, connected) => Semantics(
        button: true,
        enabled: connected,
        child: Opacity(
          opacity: connected ? 1 : 0.4,
          child: _buildButton(context, connected),
        ),
      ),
    );
  }

  Widget _buildButton(BuildContext context, bool connected) {
    return InkWell(
      onTap: onTap == null || !connected ? null : () => onTap!(context),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          color: dexPageColors.smallButton,
        ),
        // AuTrade: at least 46 wide, wider for a longer label (such as
        // Russian "Половина"), so no language cuts it.
        constraints: const BoxConstraints(minWidth: 46),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        height: 16,
        child: Center(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: dexPageColors.smallButtonText,
            ),
          ),
        ),
      ),
    );
  }
}
