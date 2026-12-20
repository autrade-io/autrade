import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/authorize_mode.dart';
import 'package:web_dex/views/wallet/wallet_page/wallet_main/wallet_manager_search_field.dart';

class WalletManageSection extends StatelessWidget {
  const WalletManageSection({
    required this.mode,
    required this.withBalance,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChange,
    required this.onWithBalanceChange,
    required this.pinned,
    this.collapseProgress = 0.0,
    super.key,
  });
  final bool withBalance;
  final AuthorizeMode mode;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<bool> onWithBalanceChange;
  final ValueChanged<String> onSearchChange;
  final bool pinned;
  final double collapseProgress;

  @override
  Widget build(BuildContext context) {
    return isMobile
        ? _buildMobileSection(context)
        : _buildDesktopSection(context);
  }

  bool get isAuthenticated => mode == AuthorizeMode.logIn;
  Widget _buildDesktopSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  alignment: Alignment.centerLeft,
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: WalletManagerSearchField(
                    controller: searchController,
                    focusNode: searchFocusNode,
                    onChange: onSearchChange,
                  ),
                ),
                if (isAuthenticated) ...[
                  // const Spacer(),
                  const Spacer(),
                  CoinsWithBalanceCheckbox(
                    withBalance: withBalance,
                    onWithBalanceChange: onWithBalanceChange,
                  ),
                  // AuTrade: BTC, ETH and USDC are always on, so there is no
                  // Add assets button.
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Search row - always visible
          Row(
            children: [
              Expanded(
                child: WalletManagerSearchField(
                  controller: searchController,
                  focusNode: searchFocusNode,
                  onChange: onSearchChange,
                ),
              ),
            ],
          ),
          // Collapsible row with zero-balance toggle
          // Only show if authenticated (since HiddenWithoutWallet hides content when not authenticated)
          if (isAuthenticated && collapseProgress < 1.0) ...[
            SizedBox(height: (1.0 - collapseProgress) * 12),
            SizedBox(
              height: (1.0 - collapseProgress) * 36,
              child: Opacity(
                opacity: 1.0 - collapseProgress,
                child: Row(
                  children: [
                    CoinsWithBalanceCheckbox(
                      withBalance: withBalance,
                      onWithBalanceChange: onWithBalanceChange,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

}

class CoinsWithBalanceCheckbox extends StatelessWidget {
  const CoinsWithBalanceCheckbox({
    required this.withBalance,
    required this.onWithBalanceChange,
    super.key,
  });

  final bool withBalance;
  final ValueChanged<bool> onWithBalanceChange;

  @override
  Widget build(BuildContext context) {
    return LimitedBox(
      maxHeight: 44,
      // Wide enough for the label in every language, so it does not wrap
      // and get cut off.
      maxWidth: 340,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Theme.of(context).dividerColor, width: 1),
        ),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: UiCheckbox(
            key: const Key('coins-with-balance-checkbox'),
            value: withBalance,
            text: LocaleKeys.withBalance.tr(),
            onChanged: onWithBalanceChange,
          ),
        ),
      ),
    );
  }
}
