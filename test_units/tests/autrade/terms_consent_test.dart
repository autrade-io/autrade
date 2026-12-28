// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/model/wallet.dart';
import 'package:web_dex/services/storage/base_storage.dart';
import 'package:web_dex/shared/utils/login_mode.dart';
import 'package:web_dex/shared/utils/terms_consent.dart';
import 'package:web_dex/shared/widgets/disclaimer/eula_tos_checkboxes.dart';
import 'package:web_dex/views/wallets_manager/widgets/wallet_login.dart';

class _MemoryStorage implements BaseStorage {
  final Map<String, dynamic> data = {};
  @override
  Future<bool> delete(String key) async => data.remove(key) != null;
  @override
  Future<dynamic> read(String key) async => data[key];
  @override
  Future<bool> write(String key, dynamic value) async {
    data[key] = value;
    return true;
  }
}

/// The sign-in gate as WalletLogIn wires it: the password field's submit
/// (Enter or a password manager's autofill) goes through canSubmitLogin.
class _LoginHarness extends StatefulWidget {
  const _LoginHarness({required this.onLogin});
  final VoidCallback onLogin;
  @override
  State<_LoginHarness> createState() => _LoginHarnessState();
}

class _LoginHarnessState extends State<_LoginHarness> {
  final controller = TextEditingController();
  bool ticked = false;

  void _submit() {
    if (!canSubmitLogin(
      isLoading: false,
      consentNeeded: true,
      consentTicked: ticked,
    )) {
      return;
    }
    widget.onLogin();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          PasswordTextField(
            controller: controller,
            onFieldSubmitted: _submit,
            isQuickLoginEnabled: true,
          ),
          EulaTosCheckboxes(
            isChecked: ticked,
            onCheck: (v) => setState(() => ticked = v),
          ),
        ],
      ),
    ),
  );
}

void testTermsConsent() {
  group('Login wallet type', () {
    test('a BIP39 wallet always logs in as multi-address (HD)', () {
      for (final saved in WalletType.values) {
        expect(
          loginWalletType(isBip39Seed: true, savedType: saved),
          WalletType.hdwallet,
        );
      }
    });

    test('a seed that is not BIP39 logs in as single-address', () {
      expect(
        loginWalletType(isBip39Seed: false, savedType: WalletType.hdwallet),
        WalletType.iguana,
      );
    });

    test('before the seed type is known the saved type is kept', () {
      expect(
        loginWalletType(isBip39Seed: null, savedType: WalletType.hdwallet),
        WalletType.hdwallet,
      );
    });

    test('the login dialog has no multi-address switch', () {
      final source = File(
        'lib/views/wallets_manager/widgets/wallet_login.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('HDWalletModeSwitch')));
      expect(source, contains('loginWalletType('));
    });
  });

  group('Terms consent', () {
    test('is remembered per wallet and per terms version', () async {
      final storage = _MemoryStorage();
      final consent = TermsConsent(storage: storage);
      expect(await consent.hasConsent('TEST2'), isFalse);
      await consent.record('TEST2');
      expect(await consent.hasConsent('TEST2'), isTrue);
      expect(await consent.hasConsent('TEST1-R'), isFalse);
      // An older version on record does not count.
      storage.data['autrade.termsConsent:TEST2'] = '2026-01-01';
      expect(await consent.hasConsent('TEST2'), isFalse);
    });

    test('sign-in needs a tick whenever consent is needed or unknown', () {
      expect(
        canSubmitLogin(
          isLoading: false,
          consentNeeded: true,
          consentTicked: false,
        ),
        isFalse,
      );
      expect(
        canSubmitLogin(
          isLoading: false,
          consentNeeded: null,
          consentTicked: false,
        ),
        isFalse,
      );
      expect(
        canSubmitLogin(
          isLoading: false,
          consentNeeded: true,
          consentTicked: true,
        ),
        isTrue,
      );
      expect(
        canSubmitLogin(
          isLoading: false,
          consentNeeded: false,
          consentTicked: false,
        ),
        isTrue,
      );
      expect(
        canSubmitLogin(
          isLoading: true,
          consentNeeded: false,
          consentTicked: true,
        ),
        isFalse,
      );
    });

    testWidgets('the terms box starts unticked and follows only a tap', (
      tester,
    ) async {
      var value = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => EulaTosCheckboxes(
                isChecked: value,
                onCheck: (v) => setState(() => value = v),
              ),
            ),
          ),
        ),
      );
      final box = find.byKey(const Key('checkbox-eula-tos'));
      Finder tick() => find.descendant(of: box, matching: find.byType(Icon));
      expect(tick(), findsNothing);
      await tester.tap(box);
      await tester.pump();
      expect(value, isTrue);
      expect(tick(), findsOneWidget);
    });

    testWidgets('autofill or Enter without a tick does not sign in', (
      tester,
    ) async {
      var logins = 0;
      await tester.pumpWidget(_LoginHarness(onLogin: () => logins++));
      final field = find.byType(TextFormField);

      // A password manager fills the whole password at once.
      await tester.enterText(field, 'Autofilled-Password-1');
      await tester.pump(const Duration(milliseconds: 400));
      expect(logins, 0);

      // Enter on the password field.
      await tester.showKeyboard(field);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(logins, 0);

      // After a real tick, Enter signs in.
      await tester.tap(find.byKey(const Key('checkbox-eula-tos')));
      await tester.pump();
      await tester.showKeyboard(field);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(logins, 1);
    });
  });
}
