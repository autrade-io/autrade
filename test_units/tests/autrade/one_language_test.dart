// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/widgets/locale_rebuilder.dart';
import 'package:web_dex/views/settings/widgets/general_settings/app_version_number.dart';

/// One page, one language: every visible text follows the app language.
///
/// Fails when a visible text is hard-coded in the code, when a text the code
/// asks for is missing from a language, when a language keeps an English
/// text that is not on the short list of names and loanwords below, or when
/// a language switch leaves old text on the screen.
void testOneLanguage() {
  const locales = ['en', 'ar', 'de', 'es', 'fr', 'he', 'ru', 'zh'];
  Map<String, dynamic> read(String l) =>
      jsonDecode(File('assets/translations/$l.json').readAsStringSync())
          as Map<String, dynamic>;

  group('One language per page', () {
    test('no visible text is hard-coded in the screens', () {
      final pattern = RegExp(
        r'''(?:\b(?:Text|SelectableText|AutoScrollText|TextSpan|Tooltip|SnackBar|AlertDialog)\s*\(\s*|\b(?:text|title|label|hintText|labelText|tooltip|message|semanticsLabel|helperText|content|subtitle|errorText|placeholder|buttonText|description|header|caption)\s*:\s*(?:const\s+)?(?:Text\s*\(\s*)?)('|")((?:\\.|(?!\1).)*?)\1(\s*\.tr\()?''',
        dotAll: true,
      );
      // Texts that are not words of any language: file paths, tickers,
      // web addresses and a command template.
      final allowed = [
        RegExp(r'^/'),
        RegExp(r'^signmessage '),
        RegExp(r'^[a-z0-9.-]+\.(com|io)$'),
        RegExp(r'^\+KMD $'),
      ];
      final found = <String>[];
      for (final dir in ['lib/views', 'lib/shared', 'lib/sdk']) {
        for (final file in Directory(dir).listSync(recursive: true)) {
          if (file is! File || !file.path.endsWith('.dart')) continue;
          final src = file.readAsStringSync();
          for (final m in pattern.allMatches(src)) {
            if (m.group(3) != null) continue; // a translation key
            final literal = m.group(2)!;
            // Leave out what the code fills in: values, amounts, tickers.
            final words = literal
                .replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '')
                // A literal cut at a quote inside "${...}" ends in code.
                .replaceAll(RegExp(r'\$\{.*', dotAll: true), '')
                .replaceAll(RegExp(r"'[^']*'"), '');
            if (!RegExp('[A-Za-z]{3,}').hasMatch(words)) continue;
            if (allowed.any((a) => a.hasMatch(literal))) continue;
            final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
            found.add('${file.path}:$line: $literal');
          }
        }
      }
      expect(found, isEmpty, reason: 'Move these texts to the translations');
    });

    test('every text the code asks for is in all 8 languages', () {
      final keys = <String>{};
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        if (file.path.contains('/generated/')) continue;
        final src = file.readAsStringSync();
        keys.addAll(
          RegExp(r'LocaleKeys\.(\w+)').allMatches(src).map((m) => m[1]!),
        );
        keys.addAll(RegExp(r"'(\w+)'\.tr\(").allMatches(src).map((m) => m[1]!));
      }
      expect(keys.length, greaterThan(500));
      for (final l in locales) {
        final file = read(l);
        final missing = keys.where((k) => !file.containsKey(k)).toList();
        expect(missing, isEmpty, reason: '$l.json is missing $missing');
        for (final k in keys) {
          final value = file[k];
          final text = value is String ? value : jsonEncode(value);
          expect(text.trim(), isNotEmpty, reason: '$l.json has an empty $k');
        }
      }
    });

    test('no language keeps an English text, apart from names', () {
      // Brand and product names, and short forms used in every language.
      const names = {
        'alertDialogBitrefill',
        'api',
        'dex',
        'feedbackFormDiscord',
        'feedbackFormMatrix',
        'feedbackFormTelegram',
        'infoLinkLlms',
        'komodoWallet',
        'metamask',
        'nft',
      };
      // Words that German, Spanish and French readers use as they are.
      const loanwords = {
        'de': {
          'asset', 'assets', 'auiAuStatusTitle', 'auiFeesMaker', //
          'auiFeesTaker', 'auiKeyResExplorer', 'auiKeyResWallets',
          'auiKeyResWebsite', 'auiSaleState', 'auiTradingOffDetails',
          'blockchain', 'bridge', 'coin', 'commit', 'details',
          'disclaimerAcceptEulaCheckbox', 'faucet', 'feedback', 'hash',
          'logs', 'maker', 'max', 'memo', 'memoOptional', 'nfts',
          'optional', 'orders', 'passphrase', 'performance', 'portfolio',
          'pubkey', 'seed', 'status', 'support', 'swap', 'taker', 'token',
          'trend', 'wallet',
        },
        'es': {
          'auiErrorWithDetails', 'auiOrderBookTotal', 'blockchain', //
          'commit', 'disclaimerAcceptEulaCheckbox', 'faucet', 'hash',
          'memo', 'qrScannerErrorTitle', 'settingsMenuGeneral', 'token',
        },
        'fr': {
          'auiReportSuggestion', 'blockchain', 'commit', 'confirmations', //
          'date', 'exact', 'faucet', 'hash', 'important', 'max',
          'maxCount', 'minCount', 'passphrase', 'performance', 'pubkeyType',
          'token', 'transactions', 'type', 'version', 'volume',
          'withdrawDestination',
        },
      };
      final en = read('en');
      for (final l in locales.skip(1)) {
        final file = read(l);
        final same = <String>[];
        en.forEach((k, v) {
          if (v is! String || file[k] != v) return;
          final words = v.replaceAll(RegExp(r'\{[^}]*\}'), '');
          if (!RegExp('[A-Za-z]{3,}').hasMatch(words)) return;
          if (names.contains(k) || (loanwords[l]?.contains(k) ?? false)) {
            return;
          }
          same.add(k);
        });
        expect(same, isEmpty, reason: '$l.json still has English: $same');
      }
    });

    test('the texts that showed mixed languages are translated', () {
      for (final l in locales.skip(1)) {
        final file = read(l);
        final en = read('en');
        for (final k in ['connectSomething', 'auiTechDetails', 'auiBasedOn']) {
          expect(file[k], isNot(en[k]), reason: '$l $k');
        }
        // The attribution keeps both names as written, in every language.
        expect(file['auiBasedOn'], contains('AuTrade.io'), reason: l);
        expect(file['auiBasedOn'], contains('AurumCoin.com'), reason: l);
        expect(file['auiAuClub'], isNot(contains('Member Club')), reason: l);
      }
      expect(read('en')['auiBasedOn'], AutradeAttribution.text);
      // The phrase to type in Hebrew is Hebrew, and the warning asks for it.
      final he = read('he');
      final phrase = he['customSeedIUnderstand'] as String;
      expect(RegExp('[A-Za-z]').hasMatch(phrase), isFalse);
      expect(he['customSeedWarningText'], contains('"$phrase"'));
    });

    test('the terms allow the attribution in the app language', () {
      for (final f in [
        'ADDITIONAL-TERMS',
        'assets/legal/AUTRADE-ADDITIONAL-TERMS.txt',
      ]) {
        final text = File(f).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
        expect(
          text,
          contains(
            'On a screen shown in another language, the words may be shown '
            'in that language, as long as the names AuTrade.io, AurumCoin '
            'and AurumCoin.com and the links stay as written above.',
          ),
          reason: f,
        );
      }
    });

    test('the app redraws every screen when the language changes', () {
      final root = File('lib/bloc/app_bloc_root.dart').readAsStringSync();
      expect(root, contains('LocaleRebuilder(child:'));
    });

    testWidgets('a language switch leaves no old text on the screen', (
      tester,
    ) async {
      final hebrew = read('he')['auiTechDetails'] as String;
      final english = read('en')['auiTechDetails'] as String;
      SharedPreferences.setMockInitialValues({});
      await EasyLocalization.ensureInitialized();
      final appKey = GlobalKey();
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('en'), Locale('he')],
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('he'),
          saveLocale: false,
          useOnlyLangCode: true,
          path: 'unused',
          assetLoader: _TwoLanguages(hebrew: hebrew, english: english),
          child: Builder(
            builder: (context) => MaterialApp(
              key: appKey,
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              builder: (context, child) => LocaleRebuilder(child: child!),
              home: const Scaffold(body: _StaleWhenNotRedrawn()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(hebrew), findsOneWidget);
      await appKey.currentContext!.setLocale(const Locale('en'));
      await tester.pumpAndSettle();
      expect(find.text(hebrew), findsNothing);
      expect(find.text(english), findsOneWidget);
      await appKey.currentContext!.setLocale(const Locale('he'));
      await tester.pumpAndSettle();
      expect(find.text(english), findsNothing);
      expect(find.text(hebrew), findsOneWidget);
    });
  });
}

/// Like the "Technical details" button before the fix: it reads its text in build but
/// does not watch the language, so it only changes when it is redrawn.
class _StaleWhenNotRedrawn extends StatelessWidget {
  const _StaleWhenNotRedrawn();

  @override
  Widget build(BuildContext context) => const _Label(); // a const child is never rebuilt by its parent
}

class _Label extends StatefulWidget {
  const _Label();

  @override
  State<_Label> createState() => _LabelState();
}

class _LabelState extends State<_Label> {
  @override
  Widget build(BuildContext context) => Text(LocaleKeys.auiTechDetails.tr());
}

class _TwoLanguages extends AssetLoader {
  const _TwoLanguages({required this.hebrew, required this.english});

  final String hebrew;
  final String english;

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => {
    LocaleKeys.auiTechDetails: locale.languageCode == 'he' ? hebrew : english,
  };
}
