import 'dart:async';

import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:komodo_defi_sdk/komodo_defi_sdk.dart';
import 'package:komodo_defi_types/komodo_defi_types.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/bloc/auth_bloc/auth_bloc.dart';
import 'package:web_dex/common/screen.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/shared/widgets/password_visibility_control.dart';
import 'package:web_dex/shared/constants.dart';
import 'package:web_dex/shared/utils/hd_wallet_mode_preference.dart';
import 'package:web_dex/shared/utils/terms_consent.dart';
import 'package:web_dex/shared/widgets/disclaimer/eula_tos_checkboxes.dart';
import 'package:web_dex/shared/widgets/quick_login_switch.dart';
import 'package:web_dex/views/wallets_manager/widgets/hdwallet_mode_switch.dart';
import 'package:web_dex/shared/screenshot/screenshot_sensitivity.dart';

class WalletLogIn extends StatefulWidget {
  const WalletLogIn({
    required this.wallet,
    required this.onLogin,
    required this.onCancel,
    this.initialHdMode = false,
    this.initialQuickLogin = false,
    super.key,
  });

  final Wallet wallet;
  final void Function(String, Wallet, bool) onLogin;
  final void Function() onCancel;
  final bool initialHdMode;
  final bool initialQuickLogin;

  @override
  State<WalletLogIn> createState() => _WalletLogInState();
}

class _WalletLogInState extends State<WalletLogIn> {
  final _backKeyButton = GlobalKey();
  final TextEditingController _passwordController = TextEditingController();
  late bool _isHdMode;
  bool _isQuickLoginEnabled = false;
  KdfUser? _user;
  bool? _storedHdPreference;
  // AuTrade: null while loading; true when this wallet has not agreed to the
  // current terms on this device, so the box shows and must be ticked.
  bool? _consentNeeded;
  bool _consentTicked = false;

  @override
  void initState() {
    super.initState();
    _isHdMode =
        widget.initialHdMode ||
        widget.wallet.config.type == WalletType.hdwallet;
    _isQuickLoginEnabled = widget.initialQuickLogin;
    _loadHdModePreference();
    unawaited(_fetchKdfUser());
    unawaited(_loadConsent());
  }

  Future<void> _loadConsent() async {
    final has = await TermsConsent().hasConsent(widget.wallet.name);
    if (mounted) setState(() => _consentNeeded = !has);
  }

  Future<void> _fetchKdfUser() async {
    final kdfSdk = RepositoryProvider.of<KomodoDefiSdk>(context);
    final users = await kdfSdk.auth.getUsers();
    final user = users.firstWhereOrNull(
      (user) => user.walletId.name == widget.wallet.name,
    );

    if (user != null) {
      final fallbackHdMode =
          widget.initialHdMode ||
          user.wallet.config.type == WalletType.hdwallet;
      setState(() {
        _user = user;
        _isHdMode = _storedHdPreference ?? fallbackHdMode;
      });
    }
  }

  Future<void> _loadHdModePreference() async {
    final storedPreference = await readHdWalletModePreference(widget.wallet.id);
    if (!mounted || storedPreference == null) return;
    setState(() {
      _storedHdPreference = storedPreference;
      _isHdMode = storedPreference;
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _submitLogin() {
    final authState = context.read<AuthBloc>().state;
    // Enter, a password manager's autofill and the button all come here, so
    // none of them can sign in without an active tick when one is needed.
    if (!canSubmitLogin(
      isLoading: authState.isLoading,
      consentNeeded: _consentNeeded,
      consentTicked: _consentTicked,
    )) {
      return;
    }
    if (_consentNeeded == true) {
      unawaited(TermsConsent().record(widget.wallet.name));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final WalletType derivedType =
          _isHdMode && _user != null && _user!.isBip39Seed == true
          ? WalletType.hdwallet
          : WalletType.iguana;

      final Wallet walletToUse = widget.wallet.copyWith(
        config: widget.wallet.config.copyWith(type: derivedType),
      );

      widget.onLogin(
        _passwordController.text,
        walletToUse,
        _isQuickLoginEnabled,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthBlocState>(
      builder: (context, state) {
        final errorMessage =
            state.authError?.type == AuthExceptionType.incorrectPassword
            ? LocaleKeys.incorrectPassword.tr()
            : state.authError?.message;

        return AutofillGroup(
          child: ScreenshotSensitive(
            child: Column(
              mainAxisSize: isMobile ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Text(
                  LocaleKeys.walletLogInTitle.tr(),
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontSize: 18),
                ),
                const SizedBox(height: 24),
                UiTextFormField(
                  key: const Key('wallet-field'),
                  initialValue: widget.wallet.name,
                  readOnly: true,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.username],
                ),
                const SizedBox(height: 16),
                PasswordTextField(
                  onFieldSubmitted: state.isLoading ? null : _submitLogin,
                  controller: _passwordController,
                  errorText: errorMessage,
                  autofillHints: const [AutofillHints.password],
                  isQuickLoginEnabled: _isQuickLoginEnabled,
                ),
                const SizedBox(height: 32),
                QuickLoginSwitch(
                  value: _isQuickLoginEnabled,
                  onChanged: (value) {
                    setState(() => _isQuickLoginEnabled = value);
                  },
                ),
                const SizedBox(height: 16),
                if (_user != null && _user!.isBip39Seed == true) ...[
                  HDWalletModeSwitch(
                    value: _isHdMode,
                    onChanged: (value) {
                      setState(() => _isHdMode = value);
                      unawaited(
                        storeHdWalletModePreference(widget.wallet.id, value),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                ],
                if (_consentNeeded == true) ...[
                  EulaTosCheckboxes(
                    key: const Key('login-eula-checks'),
                    isChecked: _consentTicked,
                    onCheck: (ticked) =>
                        setState(() => _consentTicked = ticked),
                  ),
                  const SizedBox(height: 24),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.0),
                  child: UiPrimaryButton(
                    key: const Key('wallet-login-button'),
                    height: 50,
                    text: state.isLoading
                        ? '${LocaleKeys.pleaseWait.tr()}...'
                        : LocaleKeys.logIn.tr(),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    onPressed:
                        canSubmitLogin(
                          isLoading: state.isLoading,
                          consentNeeded: _consentNeeded,
                          consentTicked: _consentTicked,
                        )
                        ? _submitLogin
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                UiUnderlineTextButton(
                  key: _backKeyButton,
                  onPressed: widget.onCancel,
                  text: LocaleKeys.cancel.tr(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class PasswordTextField extends StatefulWidget {
  const PasswordTextField({
    required this.onFieldSubmitted,
    required this.controller,
    super.key,
    this.errorText,
    this.autofillHints,
    this.isQuickLoginEnabled = false,
  });

  final String? errorText;
  final TextEditingController controller;
  final void Function()? onFieldSubmitted;
  final Iterable<String>? autofillHints;
  final bool isQuickLoginEnabled;

  @override
  State<PasswordTextField> createState() => _PasswordTextFieldState();
}

class _PasswordTextFieldState extends State<PasswordTextField> {
  bool _isPasswordObscured = true;
  Timer? _autoSubmitTimer;
  String _previousValue = '';
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
    widget.controller.addListener(_onPasswordChanged);
  }

  @override
  void dispose() {
    _autoSubmitTimer?.cancel();
    widget.controller.removeListener(_onPasswordChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onPasswordChanged() {
    if (!widget.isQuickLoginEnabled) return;

    final currentValue = widget.controller.text;
    final previousValue = _previousValue;
    final lengthDifference = (currentValue.length - previousValue.length).abs();

    // Detect multi-character input; avoid blindly assuming password manager
    if (lengthDifference >= 3 && currentValue.isNotEmpty) {
      // Cancel any existing timer
      _autoSubmitTimer?.cancel();

      // Capture the value at the time of scheduling to compare later
      final scheduledAfterValue = currentValue;

      // Set a short delay to allow for potential additional input
      _autoSubmitTimer = Timer(const Duration(milliseconds: 300), () async {
        if (!mounted) return;

        // Ensure quick login is still enabled and callback available
        if (!widget.isQuickLoginEnabled || widget.onFieldSubmitted == null) {
          return;
        }

        // AuTrade: the clipboard is never read here. Reading it made the
        // browser ask for clipboard access right after sign-in; it is read
        // only when the user presses a paste button.

        // Double-check that the field still has the same content we scheduled on
        // and still has content
        final latestText = widget.controller.text;
        if (latestText.isNotEmpty && latestText == scheduledAfterValue) {
          widget.onFieldSubmitted!.call();
        }
      });
    }

    _previousValue = currentValue;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        UiTextFormField(
          key: const Key('create-password-field'),
          autofocus: true,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          controller: widget.controller,
          obscureText: _isPasswordObscured,
          errorText: widget.errorText,
          autofillHints: widget.autofillHints ?? const [AutofillHints.password],
          maxLength: passwordMaxLength,
          counterText: '',
          hintText: LocaleKeys.walletCreationPasswordHint.tr(),
          suffixIcon: PasswordVisibilityControl(
            onVisibilityChange: onVisibilityChange,
          ),
          onFieldSubmitted: (_) => widget.onFieldSubmitted?.call(),
          focusNode: _focusNode,
        ),
      ],
    );
  }

  // ignore: avoid_positional_boolean_parameters
  void onVisibilityChange(bool isPasswordObscured) {
    setState(() {
      _isPasswordObscured = isPasswordObscured;
    });
  }
}
