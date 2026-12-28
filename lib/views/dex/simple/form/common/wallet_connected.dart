// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/model/authorize_mode.dart';

/// Builds [builder] with whether a wallet is connected. Where no
/// [AuthBloc] is above (a lone widget in a test), it counts as connected,
/// so the old behaviour stays.
class WalletConnectedBuilder extends StatelessWidget {
  const WalletConnectedBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool connected) builder;

  @override
  Widget build(BuildContext context) {
    AuthBloc? auth;
    try {
      auth = BlocProvider.of<AuthBloc>(context);
    } catch (_) {
      auth = null;
    }
    if (auth == null) return builder(context, true);
    return BlocSelector<AuthBloc, AuthBlocState, bool>(
      bloc: auth,
      selector: (state) => state.mode == AuthorizeMode.logIn,
      builder: builder,
    );
  }
}
