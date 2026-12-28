// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rational/rational.dart';
import 'package:web_dex/blocs/maker_form_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/views/dex/dex_helpers.dart';

/// How far below the market price an offer may be before AuTrade warns.
const double makerPriceWarnBelowPercent = 10;

/// How far below the market price an offer may be before the user must tick
/// a box that says they understand.
const double makerPriceConfirmBelowPercent = 30;

/// How risky an offer's price is: none, a warning, or a warning plus a box
/// the user must tick.
enum MakerPriceRisk { none, warn, confirm }

/// Risk for an offer priced [diffPercent] from the market price (negative is
/// below the market). A price above the market only means a slower fill, so
/// it is not a risk. With no market price there is nothing to compare.
MakerPriceRisk makerPriceRisk(double? diffPercent) {
  if (diffPercent == null) return MakerPriceRisk.none;
  final below = -diffPercent;
  if (below > makerPriceConfirmBelowPercent) return MakerPriceRisk.confirm;
  if (below > makerPriceWarnBelowPercent) return MakerPriceRisk.warn;
  return MakerPriceRisk.none;
}

/// Percent difference of the offer price from the market price, or null when
/// a price or a coin is missing.
double? makerPriceDiff(MakerFormBloc bloc, [Rational? price]) {
  final rate = price ?? bloc.price;
  final base = bloc.sellCoin?.usdPrice?.price?.toDouble();
  final rel = bloc.buyCoin?.usdPrice?.price?.toDouble();
  if (rate == null || rate == Rational.zero || base == null || rel == null) {
    return null;
  }
  if (base <= 0 || rel <= 0) return null;
  return compareToCex(base, rel, rate);
}

/// The price at which the user ticked the box. A new price needs a new tick.
final ValueNotifier<Rational?> makerPriceAcceptedAt = ValueNotifier(null);

/// Whether an offer at the current price may go on to the confirmation.
bool makerPriceAllowed(MakerFormBloc bloc) {
  final risk = makerPriceRisk(makerPriceDiff(bloc));
  if (risk != MakerPriceRisk.confirm) return true;
  return bloc.price != null && makerPriceAcceptedAt.value == bloc.price;
}

/// Warns when an offer is priced well below the market, and over
/// [makerPriceConfirmBelowPercent] asks for a tick before it can be posted.
class MakerPriceGuard extends StatelessWidget {
  const MakerPriceGuard({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final bloc = RepositoryProvider.of<MakerFormBloc>(context);
    return StreamBuilder<Rational?>(
      initialData: bloc.price,
      stream: bloc.outPrice,
      builder: (context, snapshot) {
        final price = snapshot.data;
        final diff = makerPriceDiff(bloc, price);
        final risk = makerPriceRisk(diff);
        if (risk == MakerPriceRisk.none || diff == null) {
          return const SizedBox.shrink();
        }
        final below = (-diff).toStringAsFixed(diff < -99 ? 2 : 0);
        final theme = Theme.of(context);
        final color = risk == MakerPriceRisk.confirm
            ? theme.colorScheme.error
            : Colors.orange.shade800;
        return Container(
          key: Key('maker-price-guard-${risk.name}'),
          width: double.infinity,
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                LocaleKeys.mkPriceBelowMarket.tr(args: [below]),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (risk == MakerPriceRisk.confirm)
                ValueListenableBuilder<Rational?>(
                  valueListenable: makerPriceAcceptedAt,
                  builder: (context, acceptedAt, _) => CheckboxListTile(
                    key: const Key('maker-price-confirm-box'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value: price != null && acceptedAt == price,
                    onChanged: (ticked) => makerPriceAcceptedAt.value =
                        ticked == true ? price : null,
                    title: Text(
                      LocaleKeys.mkPriceConfirmBox.tr(args: [below]),
                      style: theme.textTheme.bodyMedium,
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
