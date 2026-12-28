// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:web_dex/bloc/settings/settings_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/settings_menu_value.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_hold_wallet.dart';
import 'package:web_dex/shared/constants.dart';
import 'package:web_dex/shared/utils/ltr_amount.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/shared/widgets/coin_item/coin_name.dart';
import 'package:web_dex/shared/widgets/coin_item/coin_protocol_name.dart';
import 'package:web_dex/shared/widgets/coin_item/coin_ticker.dart';
import 'package:web_dex/views/autrade_info/au_discount_page.dart'
    show auScrollToSale;
import 'package:web_dex/views/common/main_menu/info_links.dart';

// AuTrade: AurumCoin (AU) in the Wallet asset lists.
//
// AU is not a trading coin in phase A (no time-locks on the AU chain), so
// this row sits beside the coin lists without touching the wallet or swap
// code. It shows no price and no 24h change: AU has no market here. When AU
// joins trading, remove this row and add AU as a normal coin; the row keeps
// the same place and look.

/// The coin's name and ticker. Brand names, not translated.
const String auCoinName = 'AurumCoin';

/// AurumCoin's ticker.
const String auCoinTicker = 'AU';

/// True when the asset search [phrase] should still show the AU row.
bool auCoinRowMatches(String phrase) {
  final p = phrase.trim().toLowerCase();
  if (p.isEmpty) return true;
  return auCoinName.toLowerCase().contains(p) ||
      auCoinTicker.toLowerCase().contains(p);
}

/// What the signed-in AU row shows.
enum AuCoinRowState {
  /// Balance not read yet, or the read failed.
  unknown,

  /// Below 0.001 AU: shows what holding it gives, and the join button.
  notMember,

  /// 0.001 AU or more, confirmed: a member of the AU club.
  member,
}

/// The row's state. A wallet with an active AU discount is a member, from
/// whichever address the discount uses (the wallet's own AU address or a
/// linked AurumCoin address). Without one, 0.001 AU or more confirmed on the
/// shown address also counts.
AuCoinRowState auCoinRowState(AuBalance? balance, {bool discount = false}) {
  if (discount) return AuCoinRowState.member;
  if (balance == null) return AuCoinRowState.unknown;
  return balance.meetsMinimum
      ? AuCoinRowState.member
      : AuCoinRowState.notMember;
}

/// True when [proof] gives this wallet the 0.05% rate now, from the address
/// linked to it ([linked], when known).
bool auCoinRowHasDiscount(
  AuDiscountProof? proof,
  String? linked,
  DateTime now,
) {
  if (proof == null || !proof.discountAt(now)) return false;
  return linked == null || proof.address == linked;
}

/// The address the row shows: the one linked for the discount, or else the
/// wallet's own AU address.
String? auCoinRowAddress({String? linked, String? hold}) => linked ?? hold;

/// A short form of an AU address: "12SoE6…UKHc".
String auShortAddress(String address) => address.length <= 12
    ? address
    : '${address.substring(0, 6)}\u2026${address.substring(address.length - 4)}';

/// True when "Hide 0 balance assets" should hide the AU row: nothing
/// confirmed and nothing on its way.
bool auCoinRowIsEmpty(AuBalance? balance) {
  if (balance == null) return true;

  /// True when the amount [v] is zero or cannot be read.
  bool zero(String v) => (double.tryParse(v) ?? 0) == 0;
  return zero(balance.confirmed) && zero(balance.waiting);
}

/// An amount with the AU ticker, kept left to right inside right-to-left
/// text so it reads "0.001 AU" in Hebrew and Arabic too.
String auAmountText(String amount) => ltrAmount(amount, auCoinTicker);

/// Opens the AU discount screen; with [toSale] it scrolls to the one-time
/// AU offer, as the Wallet page's AU card does.
void openAuMembersClub({bool toSale = true}) {
  auScrollToSale.value = toSale;
  openAuTradeInfoScreen(SettingsMenuValue.auDiscount);
}

/// The official AurumCoin logo file.
const String auCoinLogoAsset = 'assets/logo/aurumcoin_logo.png';

/// The official AurumCoin logo, square with rounded corners so that its
/// "79" and "Aurumcoin" corners stay whole at coin-icon size.
class AuCoinLogo extends StatelessWidget {
  const AuCoinLogo({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      key: const Key('au-coin-logo'),
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        auCoinLogoAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        semanticLabel: auCoinName,
        // If the file is missing, a gold square with "AU" keeps the row whole.
        errorBuilder: (context, error, stack) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          color: autradeGold,
          child: Text(
            auCoinTicker,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: autradeCharcoal,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.36,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// The gold check mark and words of an AU club member: small in the wallet
/// row, larger and bold on the AU discount page.
class AuMemberMark extends StatelessWidget {
  const AuMemberMark({super.key, required this.text, this.large = false});

  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = autradeHeadingColor(context);
    final theme = Theme.of(context);
    final style = large
        ? theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            height: 1.4,
          )
        : theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Padding(
          padding: EdgeInsets.only(top: large ? 1 : 0),
          child: Icon(Icons.verified, size: large ? 20 : 16, color: color),
        ),
        SizedBox(width: large ? 8 : 4),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}

/// The gold outlined "Join the AU members club" button.
class AuJoinClubButton extends StatelessWidget {
  const AuJoinClubButton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = autradeHeadingColor(context);
    return OutlinedButton(
      key: const Key('au-coin-join'),
      onPressed: openAuMembersClub,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: autradeGold.withValues(alpha: 0.9)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        LocaleKeys.auiCoinJoin.tr(),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// The smaller sizes the AU offer tries, in order, when the normal one
/// does not fit on one line. The last is the size of the "AU" line under
/// the name.
const List<double> auOfferSmallerFontSizes = [14, 12];

/// The style for the AU offer [text] in [maxWidth]: [base] when the text
/// fits on one line, else the first of [auOfferSmallerFontSizes] (below
/// the base size) that fits, else the smallest.
TextStyle? auOfferStyle(
  String text,
  TextStyle? base,
  double maxWidth, {
  required TextDirection textDirection,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  if (!maxWidth.isFinite) return base;

  /// True when the offer fits on one line in [style].
  bool fits(TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout(maxWidth: maxWidth);
    final result = !painter.didExceedMaxLines;
    painter.dispose();
    return result;
  }

  if (fits(base)) return base;
  final baseSize = base?.fontSize ?? 14;
  final smaller = auOfferSmallerFontSizes.where((s) => s < baseSize);
  if (smaller.isEmpty) return base;
  final start = base ?? const TextStyle();
  for (final size in smaller) {
    final style = start.copyWith(fontSize: size);
    if (fits(style)) return style;
  }
  return start.copyWith(fontSize: smaller.last);
}

/// The AU offer line: normal size where it fits on one line, smaller
/// where the row is narrow, as on a folded phone.
class AuOfferText extends StatelessWidget {
  const AuOfferText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Text(
        text,
        key: const Key('au-coin-offer'),
        style: auOfferStyle(
          text,
          DefaultTextStyle.of(context).style.merge(style),
          constraints.maxWidth,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        ),
      ),
    );
  }
}

/// The AU row for the asset list before a wallet is connected: logo and
/// name, the one-time offer in place of price, change and chart, and the
/// join button. The logo, the name and the button open the AU page.
class AuOfferCoinRow extends StatelessWidget {
  const AuOfferCoinRow({super.key = const Key('au-coin-row-offer')});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final offer = AuOfferText(
      LocaleKeys.auiCoinOffer.tr(),
      style: theme.textTheme.bodyMedium,
    );
    final name = InkWell(
      key: const Key('au-coin-name'),
      onTap: openAuMembersClub,
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AuCoinLogo(),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                Text(
                  auCoinName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 14,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  auCoinTicker,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.dividerColor, width: 1),
      ),
      color: theme.cardTheme.color,
      clipBehavior: Clip.hardEdge,
      type: MaterialType.card,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: isMobile
            // Phone: name, then the offer, then the button on its own line.
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  name,
                  const SizedBox(height: 10),
                  offer,
                  const SizedBox(height: 10),
                  const Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: AuJoinClubButton(),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: name,
                    ),
                  ),
                  Expanded(flex: 4, child: offer),
                  const Expanded(
                    flex: 2,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: AuJoinClubButton(),
                    ),
                  ),
                  // The other rows keep this room for their expand button.
                  const SizedBox(width: 48),
                ],
              ),
      ),
    );
  }
}

/// The AU row in a connected wallet: the wallet's own AU address balance,
/// read from the AU discount service. Below 0.001 AU it says what holding
/// 0.001 AU gives and shows the join button; at 0.001 AU or more it shows
/// the member state.
class AuWalletCoinRow extends StatefulWidget {
  const AuWalletCoinRow({
    super.key = const Key('au-coin-row-wallet'),
    this.hideIfEmpty = false,
    this.service,
    this.readAddress,
    this.linkedAddress,
    this.proof,
  });

  /// "Hide 0 balance assets" is on.
  final bool hideIfEmpty;
  final AuDiscountService? service;

  /// Reads the wallet's AU address. Tests replace it.
  final Future<String> Function()? readAddress;

  /// The AU address linked to this wallet for the discount, and the current
  /// discount proof. Default: the app's AU discount keeper. Tests replace
  /// them.
  final ValueNotifier<String?>? linkedAddress;
  final ValueNotifier<AuDiscountProof?>? proof;

  @override
  State<AuWalletCoinRow> createState() => _AuWalletCoinRowState();
}

/// Reads the AU balance of the shown address and redraws the row.
class _AuWalletCoinRowState extends State<AuWalletCoinRow> {
  late final AuDiscountService _service = widget.service ?? AuDiscountService();
  late final ValueNotifier<String?> _linked =
      widget.linkedAddress ?? AuDiscountKeeper.instance.linkedAddress;
  late final ValueNotifier<AuDiscountProof?> _proof =
      widget.proof ?? auDiscountProof;
  AuBalance? _balance;

  /// The address whose balance [_balance] is.
  String? _shown;
  String? _hold;
  int _loads = 0;

  @override
  void initState() {
    super.initState();
    _linked.addListener(_onChange);
    _proof.addListener(_onChange);
    if (widget.readAddress == null) {
      // Reads which address this wallet's discount uses, as the Fees line
      // does. It never throws.
      final sdk = context.read<KomodoDefiSdk>();
      AuDiscountKeeper.instance.refresh(sdk);
    }
    _load();
  }

  @override
  void dispose() {
    _linked.removeListener(_onChange);
    _proof.removeListener(_onChange);
    super.dispose();
  }

  /// The linked address or the discount changed: show the new address's
  /// balance when it is another address, and redraw.
  void _onChange() {
    if (!mounted) return;
    final want = auCoinRowAddress(linked: _linked.value, hold: _hold);
    if (want != null && want != _shown) {
      _load();
    } else {
      setState(() {});
    }
  }

  /// Reads the wallet's own AU address once, then the balance of the address
  /// the row shows. A newer load wins over an older one.
  Future<void> _load() async {
    final load = ++_loads;
    final reader = widget.readAddress;
    final KomodoDefiSdk? sdk = reader == null
        ? context.read<KomodoDefiSdk>()
        : null;
    if (_hold == null) {
      try {
        _hold = reader != null
            ? await reader()
            : await AuHoldWallet.readAddress(sdk!);
      } catch (_) {
        // This wallet has no AU address of its own; a linked one still shows.
      }
    }
    try {
      final address = auCoinRowAddress(linked: _linked.value, hold: _hold);
      if (address == null) return;
      final balance = await _service.balance(address);
      if (mounted && load == _loads) {
        setState(() {
          _shown = address;
          _balance = balance;
        });
      }
    } catch (_) {
      // No AU address in this wallet, or the service can't be reached: the
      // row shows "--", and the join button unless the discount is active.
      if (mounted && load == _loads) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final linked = _linked.value;
    // A balance read for another address than the one to show now waits for
    // the new read.
    final balance = _shown == auCoinRowAddress(linked: linked, hold: _hold)
        ? _balance
        : null;
    final discount = auCoinRowHasDiscount(_proof.value, linked, DateTime.now());
    if (widget.hideIfEmpty && !discount && auCoinRowIsEmpty(balance)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final hideBalances = context.select(
      (SettingsBloc bloc) => bloc.state.hideBalances,
    );
    final state = auCoinRowState(balance, discount: discount);
    final amountStyle = isMobile
        ? theme.textTheme.headlineMedium
        : theme.textTheme.bodyMedium;
    final small = theme.textTheme.bodySmall;
    final String amount = hideBalances
        ? '$maskedBalanceText $auCoinTicker'
        : balance == null
        ? auAmountText('--')
        : auAmountText(balance.confirmed);
    final waiting = balance != null && !hideBalances && balance.waiting != '0'
        ? LocaleKeys.auiCoinConfirming.tr(args: [auAmountText(balance.waiting)])
        : null;

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AuCoinLogo(),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CoinTicker(
                    coinId: auCoinTicker,
                    style: TextStyle(fontSize: 14, height: 1),
                  ),
                  const SizedBox(width: 4),
                  const Flexible(
                    child: CoinName(
                      text: auCoinName,
                      style: TextStyle(fontSize: 14, height: 1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              CoinProtocolName(text: LocaleKeys.auiCoinHoldOnly.tr()),
            ],
          ),
        ),
      ],
    );

    final List<Widget> right = [
      Text(amount, key: const Key('au-coin-balance'), style: amountStyle),
      if (linked != null && linked != _hold) ...[
        const SizedBox(height: 2),
        Text(
          LocaleKeys.auiCoinLinkedFrom.tr(
            args: ['\u2066${auShortAddress(linked)}\u2069'],
          ),
          key: const Key('au-coin-linked'),
          style: small,
          textAlign: TextAlign.end,
        ),
      ],
      if (waiting != null) ...[
        const SizedBox(height: 2),
        Text(waiting, key: const Key('au-coin-waiting'), style: small),
      ],
      const SizedBox(height: 4),
      if (state == AuCoinRowState.member)
        AuMemberMark(
          key: const Key('au-coin-member'),
          text: LocaleKeys.auiCoinMember.tr(),
        )
      else
        Text(
          LocaleKeys.auiCoinHoldGives.tr(),
          key: const Key('au-coin-gives'),
          style: small,
          textAlign: TextAlign.end,
        ),
    ];

    final card = Material(
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openAuMembersClub(toSale: state != AuCoinRowState.member),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: isMobile ? 16 : 22,
          ),
          child: _layout(title, right, state),
        ),
      ),
    );
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: card);
  }

  /// Desktop: name, balance and button on one line. Phone: the button goes
  /// under the line, so the balance keeps its room.
  Widget _layout(Widget title, List<Widget> right, AuCoinRowState state) {
    final showJoin = state != AuCoinRowState.member;
    final line = Row(
      children: [
        // The other rows have their expand arrow here.
        if (!isMobile) const SizedBox(width: 32),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: title,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: right,
            ),
          ),
        ),
        if (showJoin && !isMobile) ...[
          const SizedBox(width: 12),
          const AuJoinClubButton(),
        ],
      ],
    );
    if (!isMobile || !showJoin) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [line, const SizedBox(height: 10), const AuJoinClubButton()],
    );
  }
}
