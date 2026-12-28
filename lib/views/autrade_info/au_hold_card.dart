// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:async';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_hold_wallet.dart';
import 'package:web_dex/services/au_hold/au_sale_service.dart';
import 'package:web_dex/shared/utils/ltr_amount.dart';
import 'package:web_dex/views/autrade_info/au_discount_page.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';
import 'package:web_dex/views/wallet/wallet_page/common/au_coin_row.dart';

/// The wallet's own AU address: hold only, with its balance and a button
/// that signs the discount proof with no AurumCoin wallet.
class AuHoldAddressSection extends StatefulWidget {
  const AuHoldAddressSection({
    super.key = const Key('au-hold-section'),
    this.service,
  });

  final AuDiscountService? service;

  @override
  State<AuHoldAddressSection> createState() => _AuHoldAddressSectionState();
}

/// Reads the wallet's own AU address and its balance, and links it on request.
class _AuHoldAddressSectionState extends State<AuHoldAddressSection> {
  late final AuDiscountService _service = widget.service ?? AuDiscountService();
  AuBalance? _balance;
  String? _error;
  String? _notice;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads the wallet's AU address from the engine and its AU balance from
  /// the discount service. Errors show on the card.
  Future<void> _load() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final address = await AuHoldWallet.readAddress(
        context.read<KomodoDefiSdk>(),
      );
      final balance = await _service.balance(address);
      if (mounted) setState(() => _balance = balance);
    } on AuHoldError catch (e) {
      if (mounted) setState(() => _error = auHoldErrorText(e.code));
    } on AuDiscountError catch (e) {
      if (mounted) setState(() => _error = auDiscountErrorText(e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Proves the wallet's own AU address with its own key (no AurumCoin
  /// wallet needed) and shows the result. Errors show on the card.
  Future<void> _use() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final proof = await AuDiscountKeeper.instance.linkHoldAddress(
        context.read<KomodoDefiSdk>(),
      );
      if (!mounted) return;
      setState(() {
        _notice = proof.eligible
            ? LocaleKeys.auiAuSuccess.tr()
            : proof.waitForConfirmations
            ? LocaleKeys.auiAuRecent.tr()
            : LocaleKeys.auiAuBelow.tr();
      });
    } on AuHoldError catch (e) {
      if (mounted) setState(() => _error = auHoldErrorText(e.code));
    } on AuDiscountError catch (e) {
      if (mounted) setState(() => _error = auDiscountErrorText(e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    return ValueListenableBuilder<String?>(
      valueListenable: AuHoldWallet.address,
      builder: (context, address, _) => ValueListenableBuilder<String?>(
        valueListenable: AuDiscountKeeper.instance.linkedAddress,
        builder: (context, linked, _) {
          final inUse = address != null && linked == address;
          // An AurumCoin address is linked already: say this one is only an
          // alternative.
          final externalLinked = linked != null && linked != address;
          final balance = _balance;
          return InfoSection(
            title: LocaleKeys.auiHoldTitle.tr(),
            paragraphs: [
              if (externalLinked) LocaleKeys.auiHoldAlternative.tr(),
              LocaleKeys.auiHoldText.tr(),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (address != null)
                  InfoTable(
                    key: const Key('au-hold-table'),
                    valueWidgets: {
                      LocaleKeys.auiHoldAddress.tr(): AuAddressValue(
                        address: address,
                      ),
                    },
                    rows: [
                      (LocaleKeys.auiHoldAddress.tr(), address),
                      (
                        LocaleKeys.auiHoldBalance.tr(),
                        balance == null
                            ? LocaleKeys.auiHoldBalanceUnknown.tr()
                            : ltrAmount(balance.confirmed, 'AU'),
                      ),
                      if (balance != null && balance.waiting != '0')
                        (
                          LocaleKeys.auiHoldWaiting.tr(),
                          ltrAmount(balance.waiting, 'AU'),
                        ),
                    ],
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (address != null && !inUse)
                      UiPrimaryButton(
                        key: const Key('au-hold-use'),
                        width: 300,
                        height: 40,
                        text: _busy
                            ? LocaleKeys.auiAuVerifying.tr()
                            : LocaleKeys.auiHoldUse.tr(),
                        onPressed: _busy ? null : _use,
                      ),
                    TextButton.icon(
                      key: const Key('au-hold-refresh'),
                      onPressed: _busy ? null : _load,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: Text(LocaleKeys.auiHoldRefresh.tr()),
                    ),
                  ],
                ),
                if (inUse)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      LocaleKeys.auiHoldInUse.tr(),
                      key: const Key('au-hold-in-use'),
                      style: body?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                const SizedBox(height: 8),
                // Plain words first; the key path is only for those who
                // want to move the AU with their own tools.
                Text(
                  LocaleKeys.auiHoldCantSend.tr(),
                  key: const Key('au-hold-cant-send'),
                  style: body,
                ),
                AuHoldAdvanced(text: LocaleKeys.auiHoldRecovery.tr()),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SelectableText(
                      _error!,
                      key: const Key('au-hold-error'),
                      style: body?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SelectableText(
                      _notice!,
                      key: const Key('au-hold-notice'),
                      style: body?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A small "For advanced users" row that opens to show [text], closed at
/// first so the technical steps stay out of the way.
class AuHoldAdvanced extends StatelessWidget {
  const AuHoldAdvanced({
    super.key = const Key('au-hold-advanced'),
    required this.text,
  });

  /// The technical steps shown once the row is opened.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        dense: true,
        title: Text(
          LocaleKeys.auiHoldAdvanced.tr(),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        children: [
          SelectableText(
            text,
            key: const Key('au-hold-advanced-text'),
            style: body,
          ),
        ],
      ),
    );
  }
}

/// The user-facing text for an [AuHoldError] code.
String auHoldErrorText(String code) {
  switch (code) {
    case AuHoldError.notHd:
      return LocaleKeys.auiHoldErrNotHd.tr();
    default:
      return LocaleKeys.auiHoldErrEngine.tr();
  }
}

/// "Don't have AU?": why AU is not traded yet, other ways to get it, and the
/// one-time offer (0.001 AU for 0.001 BTC), when its service says it is open.
class AuSaleSection extends StatefulWidget {
  const AuSaleSection({
    super.key = const Key('au-sale-section'),
    this.service,
    this.linkedAddress,
    this.proof,
  });

  final AuSaleService? service;

  /// The AU address linked to this wallet for the discount, and the current
  /// proof. Default: the app's AU discount keeper. Tests replace them.
  final ValueNotifier<String?>? linkedAddress;
  final ValueNotifier<AuDiscountProof?>? proof;

  @override
  State<AuSaleSection> createState() => _AuSaleSectionState();
}

/// Loads the sale status, finds an earlier order from this browser and
/// polls an open order until it is finished.
class _AuSaleSectionState extends State<AuSaleSection> {
  late final AuSaleService _service = widget.service ?? AuSaleService();
  late final ValueNotifier<String?> _linked =
      widget.linkedAddress ?? AuDiscountKeeper.instance.linkedAddress;
  late final ValueNotifier<AuDiscountProof?> _proof =
      widget.proof ?? auDiscountProof;
  AuSaleStatus? _status;
  bool _loaded = false;
  AuSaleOrder? _order;
  String? _error;
  bool _busy = false;
  Timer? _poll;

  /// Browser storage key for the order id of [auAddress].
  static String _orderKey(String auAddress) => 'autrade.auSaleOrder.$auAddress';

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Loads the sale status again after a failure.
  Future<void> _retry() async {
    setState(() => _loaded = false);
    await _init();
  }

  /// Reads the sale status and, when the service answers, the order this
  /// browser made earlier for the wallet's AU address.
  Future<void> _init() async {
    final status = await _service.status();
    if (!mounted) return;
    setState(() {
      _status = status;
      _loaded = true;
    });
    // Show an order made earlier in this browser for this wallet's address.
    if (status == null) return;
    final address = await _holdAddress();
    if (address == null || !mounted) return;
    final id = (await SharedPreferences.getInstance()).getString(
      _orderKey(address),
    );
    if (id == null) return;
    try {
      final order = await _service.order(id);
      if (mounted) setState(() => _order = order);
      _watch();
    } catch (_) {}
  }

  /// The wallet's AU address once the section above has read it (it reads
  /// it on open), without asking the engine a second time.
  Future<String?> _holdAddress() async {
    final now = AuHoldWallet.address.value;
    if (now != null) return now;
    final done = Completer<String?>();
    // Completes once the address is known.
    void listener() {
      if (AuHoldWallet.address.value != null && !done.isCompleted) {
        done.complete(AuHoldWallet.address.value);
      }
    }

    AuHoldWallet.address.addListener(listener);
    try {
      return await done.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => null,
      );
    } finally {
      AuHoldWallet.address.removeListener(listener);
    }
  }

  /// Checks the open order every 15 seconds until it is finished, and renews
  /// the AU discount once the AU has been delivered.
  void _watch() {
    _poll?.cancel();
    if (_order == null || _order!.finished) return;
    _poll = Timer.periodic(const Duration(seconds: 15), (_) async {
      final current = _order;
      if (current == null) return;
      try {
        final next = await _service.order(current.id);
        if (!mounted) return;
        setState(() => _order = next);
        if (next.finished) {
          _poll?.cancel();
          if (next.state == 'delivered') {
            AuDiscountKeeper.instance.refresh(
              context.read<KomodoDefiSdk>(),
              force: true,
            );
          }
        }
      } catch (_) {}
    });
  }

  /// Creates an order for the wallet's AU address, saves its id in this
  /// browser and starts watching it. Service errors show on the card.
  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final address =
          AuHoldWallet.address.value ??
          await AuHoldWallet.readAddress(context.read<KomodoDefiSdk>());
      final order = await _service.createOrder(address);
      await (await SharedPreferences.getInstance()).setString(
        _orderKey(address),
        order.id,
      );
      if (!mounted) return;
      setState(() => _order = order);
      _watch();
    } on AuHoldError catch (e) {
      if (mounted) setState(() => _error = auHoldErrorText(e.code));
    } on AuSaleError catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == 'ALREADY_USED'
              ? LocaleKeys.auiSaleErrUsed.tr()
              : e.code == 'SALE_NOT_OPEN'
              ? LocaleKeys.auiSaleNotOpen.tr()
              : LocaleKeys.auiSaleErrGeneric.tr(args: [e.code]),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The user-facing text for an order's state.
  String _stateText(AuSaleOrder o) {
    switch (o.state) {
      case 'awaiting_payment':
        return LocaleKeys.auiSaleStateAwaiting.tr();
      case 'payment_seen':
        return LocaleKeys.auiSaleStateSeen.tr();
      case 'paid':
      case 'sending':
        return LocaleKeys.auiSaleStatePaid.tr();
      case 'delivered':
        return LocaleKeys.auiSaleStateDelivered.tr();
      case 'expired':
        return LocaleKeys.auiSaleStateExpired.tr();
      default:
        return LocaleKeys.auiSaleStateReview.tr(args: [o.reason ?? o.state]);
    }
  }

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_linked, _proof]),
      builder: (context, _) {
        final order = _order;
        final member =
            auCoinRowHasDiscount(_proof.value, _linked.value, DateTime.now()) &&
            (order == null || order.finished);
        return member ? const AuClubMemberNote() : _offer(context);
      },
    );
  }

  /// "Don't have AU?": why AU is not traded yet, the ways to get it and the
  /// one-time offer, for a wallet with no AU discount.
  Widget _offer(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final status = _status;
    final order = _order;
    return InfoSection(
      title: LocaleKeys.auiSaleTitle.tr(),
      paragraphs: [LocaleKeys.auiSaleWhy.tr(), LocaleKeys.auiSaleOptions.tr()],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_loaded)
            Text(LocaleKeys.auiAuVerifying.tr(), style: body)
          else if (status == null) ...[
            // The offer stays in view with its button off, so the user sees
            // what it is and that only the service is missing right now.
            const _SaleButton(onPressed: null),
            const SizedBox(height: 8),
            Text(
              LocaleKeys.auiSaleUnreachable.tr(),
              key: const Key('au-sale-unreachable'),
              style: body,
            ),
            TextButton(
              key: const Key('au-sale-retry'),
              onPressed: _busy ? null : _retry,
              child: Text(LocaleKeys.auiSaleRetry.tr()),
            ),
          ] else if (!status.open && order == null) ...[
            const _SaleButton(onPressed: null),
            const SizedBox(height: 8),
            Text(
              LocaleKeys.auiSaleNotOpen.tr(),
              key: const Key('au-sale-not-open'),
              style: body?.copyWith(fontWeight: FontWeight.w600),
            ),
          ] else ...[
            if (status.testNetwork)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InfoNote(
                  key: const Key('au-sale-demo'),
                  text: LocaleKeys.auiSaleDemo.tr(),
                ),
              ),
            Text(
              LocaleKeys.auiSaleRules.tr(
                args: ['${status.btcConfirmations}', '${status.orderMinutes}'],
              ),
              style: body,
            ),
            const SizedBox(height: 10),
            if (order == null)
              _SaleButton(onPressed: _busy ? null : _start)
            else ...[
              InfoTable(
                key: const Key('au-sale-order'),
                valueWidgets: {
                  LocaleKeys.auiSaleToAddress.tr(): AuAddressValue(
                    address: order.btcAddress,
                  ),
                  LocaleKeys.auiSaleAuTo.tr(): AuAddressValue(
                    address: order.auAddress,
                  ),
                },
                rows: [
                  (
                    LocaleKeys.auiSaleSendTo.tr(),
                    ltrAmount(order.btcAmount, 'BTC'),
                  ),
                  (LocaleKeys.auiSaleToAddress.tr(), order.btcAddress),
                  (
                    LocaleKeys.auiSalePayBy.tr(),
                    DateFormat.Hm().format(order.expiresAt),
                  ),
                  (LocaleKeys.auiSaleState.tr(), _stateText(order)),
                  (LocaleKeys.auiSaleAuTo.tr(), order.auAddress),
                ],
              ),
              const SizedBox(height: 8),
              Text(LocaleKeys.auiSalePayNote.tr(), style: body),
            ],
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SelectableText(
                _error!,
                key: const Key('au-sale-error'),
                style: body?.copyWith(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

/// In place of "Don't have AU?" for a wallet with an active AU discount:
/// one gold line with the member mark, and why AU is not traded yet under
/// "For advanced users".
class AuClubMemberNote extends StatelessWidget {
  const AuClubMemberNote({super.key = const Key('au-club-member')});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuMemberMark(text: LocaleKeys.auiAuClubMember.tr(), large: true),
          const SizedBox(height: 6),
          AuHoldAdvanced(
            key: const Key('au-club-member-advanced'),
            text: LocaleKeys.auiSaleWhy.tr(),
          ),
        ],
      ),
    );
  }
}

/// The offer's button. With no [onPressed] it shows greyed out, while the
/// offer is not open or its service cannot be reached.
class _SaleButton extends StatelessWidget {
  const _SaleButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => UiPrimaryButton(
    key: const Key('au-sale-start'),
    width: 300,
    height: 40,
    text: LocaleKeys.auiSaleStart.tr(),
    onPressed: onPressed,
  );
}
