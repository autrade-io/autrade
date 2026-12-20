import 'package:flutter/material.dart';
import 'package:komodo_ui/komodo_ui.dart';
import 'package:web_dex/views/dex/simple/form/taker/coin_item/coin_name_and_protocol.dart';
import 'package:web_dex/views/dex/simple/form/taker/coin_item/trade_controller.dart';

/// Neutral icon shown before a coin is chosen.
class EmptyCoinIcon extends StatelessWidget {
  const EmptyCoinIcon({super.key, this.size = 41});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outline;
    return Container(
      key: const Key('empty-coin-icon'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Icon(
        Icons.add,
        size: size * 0.5,
        color: color.withValues(alpha: 0.8),
      ),
    );
  }
}

class CoinGroup extends StatelessWidget {
  const CoinGroup(this.controller, {Key? key}) : super(key: key);

  final TradeController controller;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: controller.onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 15),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            controller.coin == null
                ? const EmptyCoinIcon()
                : AssetLogo.ofId(controller.coin!.id),
            const SizedBox(width: 9),
            CoinNameAndProtocol(controller.coin, controller.isOpened),
            const SizedBox(width: 9),
          ],
        ),
      ),
    );
  }
}
