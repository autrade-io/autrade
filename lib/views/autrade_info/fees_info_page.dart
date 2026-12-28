// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/autrade/dynamic_minimum.dart';
import 'package:web_dex/model/autrade/fee_schedule.dart';
import 'package:web_dex/views/autrade_info/au_discount_link.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// The fee rules inside the app, read from /fees/fees.json so the app and
/// agents see the same numbers. The full page with examples is at /fees/.
class FeesInfoPage extends StatefulWidget {
  const FeesInfoPage({
    super.key = const Key('autrade-fees-page'),
    this.loader = loadFeeSchedule,
  });

  final Future<FeeSchedule> Function() loader;

  @override
  State<FeesInfoPage> createState() => _FeesInfoPageState();
}

/// Loads the fee schedule once.
class _FeesInfoPageState extends State<FeesInfoPage> {
  late final Future<FeeSchedule> _schedule = widget.loader();

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return InfoPageCard(
      title: LocaleKeys.infoLinkFees.tr(),
      titleTrailing: const AuCurrentFeeLine(),
      children: [
        const AuDiscountBox(),
        FutureBuilder<FeeSchedule>(
          future: _schedule,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return InfoNote(
                key: const Key('fees-load-error'),
                text: LocaleKeys.auiFeesLoadError.tr(),
              );
            }
            final schedule = snapshot.data;
            if (schedule == null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(LocaleKeys.auiFeesLoading.tr()),
              );
            }
            return FeeScheduleView(schedule: schedule);
          },
        ),
        const InfoFullPageLink(path: '/fees/'),
      ],
    );
  }
}

/// The fee rules from fees.json as rows: taker and maker fees, the AU
/// discount rate, the fee addresses when published, and the minimum rules.
class FeeScheduleView extends StatelessWidget {
  const FeeScheduleView({super.key, required this.schedule});

  final FeeSchedule schedule;

  /// Coin name without its network suffix, for display.
  String _coin(String abbr) => baseTicker(abbr);

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final discount = bpsToPercent(schedule.discountFeeBps);
    final buffer = schedule.bufferMultiplier;
    final share = schedule.maxNetworkFeeShare;

    return Column(
      key: const Key('fee-schedule-view'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoNote(text: LocaleKeys.auiPreviewNote.tr()),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SelectableText(
            LocaleKeys.auiAuOptionalNote.tr(),
            key: const Key('au-optional-note'),
          ),
        ),
        InfoSection(
          title: LocaleKeys.auiFeesRatesTitle.tr(),
          paragraphs: [LocaleKeys.auiFeesPaidWhen.tr()],
          child: InfoTable(
            rows: [
              (
                LocaleKeys.auiFeesTaker.tr(),
                bpsToPercent(schedule.takerFeeBps),
              ),
              (
                LocaleKeys.auiFeesTakerDiscount.tr(),
                schedule.discountLive
                    ? discount
                    : '$discount (${LocaleKeys.auiFeesNotActive.tr()})',
              ),
              (
                LocaleKeys.auiFeesMaker.tr(),
                bpsToPercent(schedule.makerFeeBps),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: AuDiscountLink(),
        ),
        InfoSection(
          title: LocaleKeys.auiFeesNetworkTitle.tr(),
          paragraphs: [LocaleKeys.auiFeesNetwork1.tr()],
        ),
        InfoSection(
          title: LocaleKeys.auiFeesMinTitle.tr(),
          paragraphs: [
            if (buffer != null && share != null)
              LocaleKeys.auiFeesDynamic.tr(
                args: [buffer.toString(), shareToPercent(share)],
              ),
          ],
          child: InfoTable(
            rows: [
              for (final entry in schedule.minTradeUsdByPair.entries)
                (
                  LocaleKeys.auiFeesDefaultFloor.tr(args: [entry.key]),
                  '\$${entry.value.toStringAsFixed(0)}',
                ),
              for (final entry in schedule.feeFloorPerCoin.entries)
                (
                  LocaleKeys.auiFeesFloor.tr(args: [_coin(entry.key)]),
                  '${entry.value} ${_coin(entry.key)}',
                ),
            ],
          ),
        ),
        InfoSection(
          title: LocaleKeys.auiFeesAddressTitle.tr(),
          paragraphs: [
            schedule.feeAddressSet
                ? LocaleKeys.auiFeesAddressSet.tr()
                : LocaleKeys.auiFeesAddressNotSet.tr(),
          ],
          child: schedule.feeAddressSet
              ? InfoTable(
                  key: const Key('fee-addresses'),
                  rows: [
                    if (schedule.feeAddressBtc != null)
                      ('Bitcoin (BTC)', schedule.feeAddressBtc!),
                    if (schedule.feeAddressEth != null)
                      ('Ethereum (ETH, USDC)', schedule.feeAddressEth!),
                  ],
                  valueWidgets: {
                    if (schedule.feeAddressBtc != null)
                      'Bitcoin (BTC)': SelectableText(
                        schedule.feeAddressBtc!,
                        textDirection: TextDirection.ltr,
                      ),
                    if (schedule.feeAddressEth != null)
                      'Ethereum (ETH, USDC)': SelectableText(
                        schedule.feeAddressEth!,
                        textDirection: TextDirection.ltr,
                      ),
                  },
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            LocaleKeys.auiFeesSource.tr(),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const InfoFileLink(label: '/fees/fees.json', path: '/fees/fees.json'),
      ],
    );
  }
}
