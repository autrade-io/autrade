// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/au_discount/au_discount_keeper.dart';
import 'package:web_dex/services/au_discount/au_discount_service.dart';
import 'package:web_dex/services/au_hold/au_sale_service.dart';
import 'package:web_dex/shared/utils/utils.dart';
import 'package:web_dex/shared/widgets/autrade_logo.dart';
import 'package:web_dex/views/autrade_info/au_hold_card.dart';
import 'package:web_dex/views/autrade_info/info_page_parts.dart';

/// The localized message for an error code from the AU balance relay.
String auDiscountErrorText(String code) {
  switch (code) {
    case AuDiscountError.unreachable:
      return LocaleKeys.auiAuErrUnreachable.tr();
    case 'BAD_ADDRESS':
    case 'CHALLENGE_BAD_ADDRESS':
      return LocaleKeys.auiAuErrAddress.tr();
    case 'CHALLENGE_EXPIRED':
    case 'UNKNOWN_OR_USED_CHALLENGE':
      return LocaleKeys.auiAuErrExpired.tr();
    case 'INVALID_SIGNATURE':
    case 'BAD_SIGNATURE_FORMAT':
      return LocaleKeys.auiAuErrSignature.tr();
    case 'ADDRESS_VOUCH_LIMIT':
      return LocaleKeys.auiAuErrLimit.tr(args: ['$auVouchLimitPerDay']);
    case 'NEED_OUTPOINTS':
      return LocaleKeys.auiAuErrOutpoints.tr();
    case 'NOT_LINKED':
      return LocaleKeys.auiAuErrNotLinked.tr();
    case 'NODE_AUTH_FAILED':
      return LocaleKeys.auiAuErrNodeAuth.tr();
    case 'NODE_UNAVAILABLE':
    case 'NODE_NOT_ON_AU_MAINNET':
    case 'SCAN_FAILED':
    case 'CHAIN_TIP_CHANGED_TRY_AGAIN':
      return LocaleKeys.auiAuErrNode.tr();
    case 'RATE_LIMITED':
    case 'ADDRESS_RATE_LIMITED':
    case 'BUSY':
      return LocaleKeys.auiAuErrBusy.tr();
    case AuDiscountError.takerKeyMismatch:
    case AuDiscountError.expired:
    case AuDiscountError.badResponse:
      return LocaleKeys.auiAuErrNotVerified.tr();
    case AuDiscountError.noTakerKey:
    case 'BAD_TAKER_KEY':
      return LocaleKeys.auiAuErrTakerKey.tr();
    default:
      return LocaleKeys.auiAuErrOther.tr(args: [code]);
  }
}

/// Proves that the user holds AU, for the 0.05% taker fee: the user pastes
/// an AU address, signs the relay's one-time message in their AurumCoin
/// wallet and pastes the signature back. Trading is off in this build, so a
/// verified address is shown but no trade uses it yet.
class AuDiscountPage extends StatefulWidget {
  const AuDiscountPage({
    super.key = const Key('autrade-au-discount-page'),
    this.service,
    this.saleService,
  });

  /// For tests. The app uses the relay at [autradeRelayUrl].
  final AuDiscountService? service;

  /// For tests. The app uses the sale service at [autradeSaleUrl].
  final AuSaleService? saleService;

  @override
  State<AuDiscountPage> createState() => _AuDiscountPageState();
}

/// Set to true before opening the AU discount screen to scroll it to the
/// one-time AU offer, as the Wallet page's AU card does.
final ValueNotifier<bool> auScrollToSale = ValueNotifier<bool>(false);

/// Holds the two-step proof flow (create message, paste signature) and the
/// service status shown on the screen.
class _AuDiscountPageState extends State<AuDiscountPage> {
  late final AuDiscountService _service = widget.service ?? AuDiscountService();
  final _saleKey = GlobalKey();
  final _address = TextEditingController();
  final _signature = TextEditingController();
  AuChallenge? _challenge;
  String? _challengeAddress;
  String? _takerKey;
  String? _error;
  String? _notice;
  bool _busy = false;
  AuRelayStatus? _health;

  @override
  void initState() {
    super.initState();
    _checkService();
    if (auScrollToSale.value) {
      auScrollToSale.value = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _saleKey.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 300),
          );
        }
      });
    }
    // Renew a linked address's proof with no new signature.
    if (context.read<AuthBloc>().state.currentUser != null) {
      AuDiscountKeeper.instance.refresh(
        context.read<KomodoDefiSdk>(),
        force: true,
      );
    }
  }

  /// Removes the link between the AU address and this wallet, then shows a
  /// notice or the error.
  Future<void> _unlink() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await AuDiscountKeeper.instance.unlink(context.read<KomodoDefiSdk>());
      if (mounted) {
        setState(() => _notice = LocaleKeys.auiAuUnlinkDone.tr());
      }
    } on AuDiscountError catch (e) {
      if (mounted) setState(() => _error = auDiscountErrorText(e.code));
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = auDiscountErrorText(AuDiscountError.noTakerKey),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks the discount service whether it runs and reaches its AU node.
  Future<void> _checkService() async {
    setState(() => _health = null);
    final health = await _service.health();
    if (mounted) setState(() => _health = health);
  }

  @override
  void dispose() {
    _address.dispose();
    _signature.dispose();
    super.dispose();
  }

  /// Asks the relay for a one-time message for the typed AU address and this
  /// wallet's taker key. Errors show on the screen and re-check the service.
  Future<void> _createMessage() async {
    final address = _address.text.trim();
    if (address.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
      _challenge = null;
      _signature.clear();
    });
    try {
      final takerKey = await AuDiscountService.takerKey(
        context.read<KomodoDefiSdk>(),
      );
      final challenge = await _service.createChallenge(
        address: address,
        takerKey: takerKey,
      );
      if (!mounted) return;
      setState(() {
        _challenge = challenge;
        _challengeAddress = address;
        _takerKey = takerKey;
      });
    } on AuDiscountError catch (e) {
      if (mounted) setState(() => _error = auDiscountErrorText(e.code));
      if (mounted) _checkService();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sends the pasted signature, stores the proof (and the link when it
  /// qualifies) and shows the result. Errors show on the screen.
  Future<void> _verify() async {
    final challenge = _challenge;
    final address = _challengeAddress;
    if (challenge == null || address == null) return;
    if (_signature.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final takerKey = _takerKey;
      // Lets this wallet, restored from its recovery phrase on another
      // device, get the link back there with no new AU signature.
      final restore = await AuDiscountKeeper.instance.restoreFor(
        context.read<KomodoDefiSdk>(),
        address,
      );
      if (!mounted) return;
      final proof = await _service.attest(
        address: address,
        challengeId: challenge.id,
        signature: _signature.text,
        takerKey: takerKey,
        previousLinkToken: takerKey == null
            ? null
            : await AuDiscountKeeper.instance.previousToken(takerKey, address),
        restore: restore,
      );
      if (!mounted) return;
      await AuDiscountKeeper.instance.remember(
        context.read<KomodoDefiSdk>(),
        address,
        proof,
        restoreSent: restore != null,
      );
      if (!mounted) return;
      setState(() {
        _notice = proof.eligible
            ? LocaleKeys.auiAuSuccess.tr()
            : proof.waitForConfirmations
            ? LocaleKeys.auiAuRecent.tr()
            : LocaleKeys.auiAuBelow.tr();
        _challenge = null;
        _signature.clear();
      });
    } on AuDiscountError catch (e) {
      if (mounted) setState(() => _error = auDiscountErrorText(e.code));
      if (mounted) _checkService();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    final signedIn = context.select<AuthBloc, bool>(
      (bloc) => bloc.state.currentUser != null,
    );
    return InfoPageCard(
      title: LocaleKeys.auiAuTitle.tr(),
      children: [
        const AuClubIntro(),
        // The steps for an address in an AurumCoin wallet come first, so the
        // action is at the top and the explanations and status follow.
        if (signedIn) ...[
          const SizedBox(height: 8),
          SelectableText(
            LocaleKeys.auiAuSignOnce.tr(),
            key: const Key('au-sign-once'),
          ),
          InfoSection(
            title: LocaleKeys.auiHoldOtherTitle.tr(),
            paragraphs: [LocaleKeys.auiHoldOtherText.tr()],
          ),
          ..._steps(context),
        ],
        const SizedBox(height: 8),
        SelectableText(
          LocaleKeys.auiAuOptionalNote.tr(),
          key: const Key('au-optional-note'),
        ),
        const SizedBox(height: 12),
        InfoNote(text: LocaleKeys.auiAuHowApplied.tr()),
        _ServiceStatus(health: _health, onCheck: _checkService),
        const AuDiscountStatus(),
        if (signedIn)
          ValueListenableBuilder<String?>(
            valueListenable: AuDiscountKeeper.instance.linkedAddress,
            builder: (context, linked, _) => linked == null
                ? const SizedBox.shrink()
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const Key('au-discount-unlink'),
                      onPressed: _busy ? null : _unlink,
                      icon: const Icon(Icons.link_off, size: 18),
                      label: Text(LocaleKeys.auiAuUnlink.tr()),
                    ),
                  ),
          ),
        if (!signedIn)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: InfoNote(
              key: const Key('au-discount-sign-in'),
              text: LocaleKeys.auiAuNeedWallet.tr(),
            ),
          )
        else ...[
          // The wallet's own AU address signs by itself; the steps for an
          // address in an AurumCoin wallet are at the top of the page.
          AuHoldAddressSection(service: widget.service),
          KeyedSubtree(
            key: _saleKey,
            child: AuSaleSection(service: widget.saleService),
          ),
        ],
      ],
    );
  }

  /// The steps for an address in an AurumCoin wallet: type the address,
  /// copy the message, sign it there, and paste the signature back.
  List<Widget> _steps(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final mono = body?.copyWith(fontFamily: 'monospace', fontSize: 13);
    final challenge = _challenge;
    return [
      InfoSection(
        title: LocaleKeys.auiAuStep1.tr(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiTextFormField(
              key: const Key('au-discount-address'),
              textDirection: TextDirection.ltr,
              controller: _address,
              hintText: LocaleKeys.auiAuAddressHint.tr(),
              readOnly: _busy,
            ),
            const SizedBox(height: 10),
            UiPrimaryButton(
              key: const Key('au-discount-create'),
              width: 220,
              height: 40,
              text: LocaleKeys.auiAuCreateMessage.tr(),
              onPressed: _busy ? null : _createMessage,
            ),
          ],
        ),
      ),
      if (challenge != null) ...[
        InfoSection(
          title: LocaleKeys.auiAuStep2.tr(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CodeBox(
                key: const Key('au-discount-message'),
                text: challenge.message,
                style: mono,
                copyLabel: LocaleKeys.auiAuCopyMessage.tr(),
              ),
              const SizedBox(height: 10),
              Text(LocaleKeys.auiAuHowToSign.tr(), style: body),
              const SizedBox(height: 6),
              // A template only, like the old site: no second box to copy.
              Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  'signmessage "ADDRESS" "TEXT"',
                  key: const Key('au-discount-console-hint'),
                  style: mono,
                ),
              ),
              const SizedBox(height: 6),
              Text(LocaleKeys.auiAuMessageExpires.tr(), style: body),
            ],
          ),
        ),
        InfoSection(
          title: LocaleKeys.auiAuStep3.tr(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiTextFormField(
                key: const Key('au-discount-signature'),
                textDirection: TextDirection.ltr,
                controller: _signature,
                hintText: LocaleKeys.auiAuSignatureHint.tr(),
                readOnly: _busy,
              ),
              const SizedBox(height: 10),
              UiPrimaryButton(
                key: const Key('au-discount-verify'),
                width: 220,
                height: 40,
                text: _busy
                    ? LocaleKeys.auiAuVerifying.tr()
                    : LocaleKeys.auiAuVerify.tr(),
                onPressed: _busy ? null : _verify,
              ),
            ],
          ),
        ),
      ],
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: SelectableText(
            _error!,
            key: const Key('au-discount-error'),
            style: body?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: SelectableText(
            _notice!,
            key: const Key('au-discount-notice'),
            style: body?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
    ];
  }
}

/// Where to get the official AurumCoin wallet.
const String aurumcoinResourcesUrl = 'https://www.aurumcoin.com/resources/';

/// The AU Member Club text, with "AurumCoin wallet" linking to the official
/// download page so people do not look for the wallet elsewhere.
class AuClubIntro extends StatelessWidget {
  const AuClubIntro({super.key});

  @override
  Widget build(BuildContext context) {
    EasyLocalization.of(context);
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final parts = LocaleKeys.auiAuClubText.tr().split('{}');
    final linkColor = theme.colorScheme.primary;
    return Text.rich(
      key: const Key('au-club-intro'),
      TextSpan(
        style: body,
        children: [
          TextSpan(
            text: '${LocaleKeys.auiAuClub.tr()} ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: parts.first),
          if (parts.length > 1) ...[
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: InkWell(
                key: const Key('au-club-wallet-link'),
                mouseCursor: SystemMouseCursors.click,
                onTap: () =>
                    launchURLString(aurumcoinResourcesUrl, inSeparateTab: true),
                child: Text(
                  LocaleKeys.auiAuClubWallet.tr(),
                  style: body?.copyWith(
                    color: linkColor,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: linkColor,
                  ),
                ),
              ),
            ),
            TextSpan(text: parts.sublist(1).join()),
          ],
        ],
      ),
    );
  }
}

/// Whether the AU discount service runs on this computer and reaches the
/// AurumCoin wallet, with a button to check again.
/// Green when the AU discount service runs, red when it does not or reports
/// a problem, and the normal text colour while it is being checked.
Color? auServiceStatusColor(BuildContext context, bool? ok) {
  if (ok == null) return null;
  if (!ok) return Theme.of(context).colorScheme.error;
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF66BB6A)
      : const Color(0xFF2E7D32);
}

/// Whether the AU discount service answers, with a button to check again.
class _ServiceStatus extends StatelessWidget {
  const _ServiceStatus({required this.health, required this.onCheck});

  final AuRelayStatus? health;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = health?.health;
    final String text;
    // null while checking: shown in the normal text colour.
    final bool? ok;
    switch (h) {
      case null:
        text = LocaleKeys.auiAuVerifying.tr();
        ok = null;
      case AuRelayHealth.notRunning:
        text = LocaleKeys.auiAuServiceOff.tr();
        ok = false;
      case AuRelayHealth.running:
        text = LocaleKeys.auiAuServiceUp.tr();
        ok = true;
      case AuRelayHealth.nodeConnected:
        text = health?.blocks == null
            ? LocaleKeys.auiAuServiceUp.tr()
            : LocaleKeys.auiAuServiceOk.tr(args: ['${health!.blocks}']);
        ok = true;
      case AuRelayHealth.nodeAuthFailed:
        text = LocaleKeys.auiAuServiceAuth.tr();
        ok = false;
      case AuRelayHealth.nodeNotAnswering:
        text = LocaleKeys.auiAuServiceNoNode.tr();
        ok = false;
      case AuRelayHealth.nodeWrongChain:
        text = LocaleKeys.auiAuServiceWrongChain.tr();
        ok = false;
    }
    return InfoSection(
      title: LocaleKeys.auiAuService.tr(),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          SelectableText(
            text,
            key: const Key('au-discount-service'),
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: auServiceStatusColor(context, ok),
            ),
          ),
          TextButton.icon(
            key: const Key('au-discount-check-service'),
            onPressed: h == null ? null : onCheck,
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(LocaleKeys.auiAuCheckAgain.tr()),
          ),
        ],
      ),
    );
  }
}

/// The current state of the AU proof: address, holding, rates and expiry.
class AuDiscountStatus extends StatelessWidget {
  const AuDiscountStatus({super.key});

  @override
  Widget build(BuildContext context) {
    // Depend on the locale so this rebuilds when the language changes,
    // even where the widget is const.
    EasyLocalization.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: AuDiscountKeeper.instance.linkedAddress,
      builder: (context, linkedAddress, _) =>
          ValueListenableBuilder<AuDiscountProof?>(
            valueListenable: auDiscountProof,
            builder: (context, proof, _) {
              final shownAddress = proof?.address ?? linkedAddress;
              final now = DateTime.now();
              final valid = proof != null && proof.isValidAt(now);
              final String holding;
              if (proof == null) {
                holding = LocaleKeys.auiAuStatusNone.tr();
              } else if (!valid) {
                holding = LocaleKeys.auiAuStatusExpired.tr();
              } else if (proof.eligible) {
                holding = LocaleKeys.auiAuStatusVerified.tr();
              } else if (proof.waitForConfirmations) {
                holding = LocaleKeys.auiAuStatusRecent.tr();
              } else {
                holding = LocaleKeys.auiAuStatusBelow.tr();
              }
              final discounted = valid && proof.discountAt(now);
              final rate = discounted ? '0.05%' : '0.10%';
              final yourRate = rate;
              return InfoSection(
                title: LocaleKeys.auiAuStatusTitle.tr(),
                paragraphs: [
                  LocaleKeys.auiAuLimit.tr(args: ['$auVouchLimitPerDay']),
                ],
                child: InfoTable(
                  key: const Key('au-discount-status'),
                  valueWidgets: {
                    if (shownAddress != null)
                      LocaleKeys.auiAuLinked.tr(): AuAddressValue(
                        address: shownAddress,
                      ),
                    // A verified discount shows in AuTrade gold; nothing is
                    // gold otherwise.
                    if (discounted) ...{
                      LocaleKeys.auiAuStatus.tr(): AuGoldValue(
                        text: holding,
                        withCheck: true,
                        key: const Key('au-discount-holding-gold'),
                      ),
                      LocaleKeys.auiAuYourRate.tr(): AuGoldValue(
                        text: yourRate,
                        key: const Key('au-discount-rate-gold'),
                      ),
                    },
                  },
                  rows: [
                    (
                      LocaleKeys.auiAuLinked.tr(),
                      shownAddress ?? LocaleKeys.auiAuNotLinked.tr(),
                    ),
                    (LocaleKeys.auiAuStatus.tr(), holding),
                    (LocaleKeys.auiAuRateStandard.tr(), '0.10%'),
                    (LocaleKeys.auiAuRateDiscount.tr(), '0.05%'),
                    (LocaleKeys.auiAuYourRate.tr(), yourRate),
                    if (valid)
                      (
                        LocaleKeys.auiAuValidUntil.tr(),
                        DateFormat.Hm().format(proof.expiresAt),
                      ),
                    if (valid && proof.blockHeight != null)
                      (
                        LocaleKeys.auiAuCheckedBlock.tr(),
                        proof.sourceMode == 'holder_outpoints'
                            ? '${proof.blockHeight} '
                                  '(${LocaleKeys.auiAuSourceNamed.tr()})'
                            : proof.sourceMode == 'full_scan'
                            ? '${proof.blockHeight} '
                                  '(${LocaleKeys.auiAuSourceFull.tr()})'
                            : '${proof.blockHeight}',
                      ),
                  ],
                ),
              );
            },
          ),
    );
  }
}

/// A value in AuTrade gold (deeper gold in the light theme, as headings),
/// optionally with a gold check, for a verified AU discount.
class AuGoldValue extends StatelessWidget {
  const AuGoldValue({super.key, required this.text, this.withCheck = false});

  final String text;
  final bool withCheck;

  @override
  Widget build(BuildContext context) {
    final gold = autradeHeadingColor(context);
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: gold);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (withCheck) ...[
          Icon(Icons.verified, size: 18, color: gold),
          const SizedBox(width: 6),
        ],
        Flexible(child: SelectableText(text, style: style)),
      ],
    );
  }
}

/// Shortens a long address in the middle: 1AuTest…ExampleAU9.
String shortenMiddle(String text, {int head = 8, int tail = 8}) {
  if (text.length <= head + tail + 1) return text;
  return '${text.substring(0, head)}…${text.substring(text.length - tail)}';
}

/// An AU address on one line: shortened in the middle, the full address on
/// hover, and a button that copies the full address.
class AuAddressValue extends StatelessWidget {
  const AuAddressValue({super.key, required this.address});

  final String address;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        key: const Key('au-discount-linked-address'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Tooltip(
              message: address,
              child: Text(
                shortenMiddle(address),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: style,
              ),
            ),
          ),
          IconButton(
            tooltip: LocaleKeys.auiAuCopyAddress.tr(),
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            onPressed: () => copyToClipBoard(context, address),
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
    );
  }
}

/// A box of text the user copies, with a copy button.
class _CodeBox extends StatelessWidget {
  const _CodeBox({
    super.key,
    required this.text,
    required this.style,
    required this.copyLabel,
  });

  final String text;
  final TextStyle? style;
  final String copyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: autradeGold.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The message is English and must be signed exactly as shown.
          Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(text, style: style),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => copyToClipBoard(context, text),
            icon: const Icon(Icons.copy, size: 16),
            label: Text(copyLabel),
          ),
        ],
      ),
    );
  }
}
