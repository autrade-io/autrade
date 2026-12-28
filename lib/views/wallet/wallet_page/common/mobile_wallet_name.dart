// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';

/// The wallet's name at the top of the wallet screen on a phone, where the
/// top bar that shows it on larger screens is not drawn.
class MobileWalletName extends StatelessWidget {
  const MobileWalletName({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthBlocState>(
      buildWhen: (a, b) =>
          a.currentUser?.walletId.name != b.currentUser?.walletId.name,
      builder: (context, state) {
        final name = state.currentUser?.walletId.name ?? '';
        if (name.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Padding(
          key: const Key('mobile-wallet-name'),
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
          child: Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 20,
                color: theme.textTheme.labelLarge?.color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
