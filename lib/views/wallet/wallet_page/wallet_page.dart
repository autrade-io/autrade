import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/coins_bloc/coins_bloc.dart';
import 'package:web_dex/model/coin.dart';
import 'package:web_dex/router/state/routing_state.dart';
import 'package:web_dex/router/state/wallet_state.dart';
import 'package:web_dex/views/wallet/coin_details/coin_details.dart';
import 'package:web_dex/views/wallet/wallet_page/wallet_main/wallet_main.dart';

class WalletPage extends StatelessWidget {
  const WalletPage({
    required this.coinAbbr,
    required this.action,
  });
  final String? coinAbbr;
  final CoinsManagerAction action;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CoinsBloc, CoinsState>(
      builder: (context, state) {
        final Coin? coin = state.walletCoins[coinAbbr ?? ''];
        if (coin != null) {
          return CoinDetails(
            key: Key(coin.abbr),
            coin: coin,
            onBackButtonPressed: _onBackButtonPressed,
          );
        }

        // AuTrade: BTC, ETH and USDC are always on, so the Add/Remove
        // assets page (with its custom token import) is never shown.
        return const WalletMain();
      },
    );
  }

  void _onBackButtonPressed() {
    routingState.resetDataForPageContent();
  }
}
