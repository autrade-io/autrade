// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_dex/services/legal_documents/legal_document.dart';
import 'package:web_dex/services/legal_documents/legal_documents_repository.dart';
import 'package:web_dex/shared/widgets/legal_documents/legal_document_view.dart';

/// An asset bundle that reads files from the repository, or from [files].
class _FileBundle extends CachingAssetBundle {
  _FileBundle([this.files]);
  final Map<String, String>? files;

  @override
  Future<ByteData> load(String key) async {
    final text = files != null ? files![key] : null;
    if (files != null && text == null) throw FlutterError('missing $key');
    final bytes = text != null
        ? utf8.encode(text)
        : File(key).readAsBytesSync();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

String _read(String path) => File(path).readAsStringSync();

int _count(String text, String start) =>
    text.split('\n').where((l) => l.startsWith(start)).length;

List<String> _sectionNumbers(String text) => RegExp(
  r'^## (\d+)\.',
  multiLine: true,
).allMatches(text).map((m) => m.group(1)!).toList();

void testLegalTranslations() {
  const langs = ['ar', 'de', 'es', 'fr', 'he', 'ru', 'zh'];
  const docs = ['terms-of-service.md', 'privacy-notice.md'];

  group('Terms of Service (English)', () {
    final terms = _read('assets/legal/terms-of-service.md');

    test('a plain summary comes before section 1', () {
      final summary = terms.indexOf('## In short');
      expect(summary, greaterThan(0));
      expect(summary, lessThan(terms.indexOf('## 1. ')));
      expect(terms.indexOf('AuTrade is open source'), lessThan(summary));
    });

    test('sections are numbered 1 to 17 with the AU sale as 7', () {
      expect(_sectionNumbers(terms), List.generate(17, (i) => '${i + 1}'));
      expect(terms, contains('## 7. The one-time AU sale'));
      expect(terms, contains('## 9. Risks'));
      expect(terms, contains('## 14. Limitation of liability'));
      expect(terms, contains('as section 14 says'));
    });

    test(
      'the AU sale section says once, 2 confirmations, no refunds, no investment',
      () {
        final sale = terms.substring(
          terms.indexOf('## 7. '),
          terms.indexOf('## 8. '),
        );
        expect(sale, contains('Once per AU address'));
        expect(sale, contains('2 confirmations'));
        expect(sale, contains('No automatic refunds'));
        expect(sale, contains('it is not an investment'));
        expect(sale, contains('not backed by gold'));
      },
    );

    test('the risks are listed by kind, including swap risks', () {
      final risks = terms.substring(
        terms.indexOf('## 9. '),
        terms.indexOf('## 10. '),
      );
      for (final kind in [
        'Market risk',
        'Swap risk',
        'Software risk',
        'Security risk',
        'Third-party risk',
        'Price data risk',
        'Regulatory risk',
        'No recovery',
      ]) {
        expect(risks, contains('**$kind:**'));
      }
      expect(risks, contains('time lock'));
    });

    test('the 0.05% tier is described as live, and English governs', () {
      expect(terms, isNot(contains('only once it is live')));
      expect(terms, contains('pay 0.05%'));
      expect(terms, contains('only the English version is binding'));
      expect(terms, contains('made with care to match the English text'));
    });

    test('no governing law, court, KYC or account freeze clause', () {
      final lower = terms.toLowerCase();
      expect(lower, isNot(contains('governing law')));
      expect(lower, isNot(contains('jurisdiction')));
      expect(lower, isNot(contains('court')));
      expect(lower, isNot(contains('freeze your account')));
      expect(lower, contains('no identity checks'));
    });

    test('the /terms/ page is built from the same text', () {
      final page = _read('web/terms/index.html');
      expect(page, contains('<h2>In short</h2>'));
      expect(page, contains('<h2>7. The one-time AU sale</h2>'));
      expect(page, contains('<h2>17. General</h2>'));
      expect(page, contains('only the English version is binding'));
    });
  });

  group('Privacy Notice (English)', () {
    final privacy = _read('assets/legal/privacy-notice.md');

    test('has an updated date and the new parts', () {
      expect(privacy, startsWith('**Updated:** December 25, 2026'));
      expect(privacy, contains('relay.autrade.io'));
      expect(privacy, contains('does not keep the signed message'));
      expect(privacy, contains('The one-time AU sale'));
      expect(privacy, contains('kept for 7 years'));
      expect(privacy, contains('keep them up to 30 days'));
      expect(privacy, contains('not linked to a wallet, address or trade'));
      expect(privacy, contains('sets no cookies'));
      expect(privacy, contains('## Under 18'));
      expect(privacy, contains('want your report deleted'));
      expect(privacy, contains('only the English version is binding'));
    });

    test('no 14-day figure is left from the earlier draft', () {
      for (final lang in ['', ...langs.map((l) => '$l/')]) {
        expect(
          _read('assets/legal/${lang}privacy-notice.md'),
          isNot(contains('14')),
          reason: lang,
        );
      }
    });
  });

  group('Translations', () {
    test('every language has both documents, in the asset list', () {
      final pubspec = _read('pubspec.yaml');
      for (final lang in langs) {
        expect(pubspec, contains('    - assets/legal/$lang/\n'));
        for (final doc in docs) {
          expect(
            File('assets/legal/$lang/$doc').existsSync(),
            isTrue,
            reason: '$lang $doc',
          );
        }
      }
    });

    test('each translation has the same shape as the English text', () {
      for (final doc in docs) {
        final en = _read('assets/legal/$doc');
        for (final lang in langs) {
          final t = _read('assets/legal/$lang/$doc');
          final why = '$lang $doc';
          expect(_count(t, '## '), _count(en, '## '), reason: why);
          expect(_count(t, '- '), _count(en, '- '), reason: why);
          expect(_count(t, '> '), _count(en, '> '), reason: why);
          expect(_sectionNumbers(t), _sectionNumbers(en), reason: why);
          expect(t, contains('2026'), reason: why);
          expect(
            t.trimLeft(),
            startsWith('_'),
            reason: '$why translation note',
          );
          expect(t, isNot(contains('TODO')), reason: why);
        }
      }
    });

    test('translations keep the facts: fees, sale, retention, link', () {
      for (final lang in langs) {
        final terms = _read('assets/legal/$lang/terms-of-service.md');
        final privacy = _read('assets/legal/$lang/privacy-notice.md');
        expect(
          terms,
          contains('(https://github.com/autrade-io/autrade)'),
          reason: lang,
        );
        expect(terms, matches(RegExp(r'0[.,]001 AU')), reason: lang);
        expect(terms, contains('2 '), reason: lang);
        expect(terms, contains('100'), reason: lang);
        for (final fact in ['30', '7', '24', 'relay.autrade.io', '3']) {
          expect(privacy, contains(fact), reason: '$lang $fact');
        }
      }
    });

    test('in Hebrew and Arabic, Latin names are isolated', () {
      const lri = '\u2066';
      for (final lang in ['he', 'ar']) {
        for (final doc in docs) {
          final t = _read('assets/legal/$lang/$doc');
          for (final m in RegExp(
            r'relay\.autrade\.io|/llms\.txt',
          ).allMatches(t)) {
            expect(
              t.substring(m.start - 1, m.start),
              lri,
              reason: '$lang $doc',
            );
          }
          expect(
            legalTextDirection(t),
            TextDirection.rtl,
            reason: '$lang $doc',
          );
        }
      }
    });
  });

  group('Loading a translation', () {
    test('the Terms and the Privacy Notice pick the app language', () {
      expect(
        LegalDocumentType.termsOfService.assetPathFor('he'),
        'assets/legal/he/terms-of-service.md',
      );
      expect(
        LegalDocumentType.privacyNotice.assetPathFor('zh'),
        'assets/legal/zh/privacy-notice.md',
      );
      expect(
        LegalDocumentType.termsOfService.assetPathFor('en'),
        'assets/legal/terms-of-service.md',
      );
      expect(
        LegalDocumentType.termsOfService.assetPathFor('ja'),
        'assets/legal/terms-of-service.md',
      );
      expect(
        LegalDocumentType.termsOfService.assetPathFor(null),
        'assets/legal/terms-of-service.md',
      );
      expect(
        LegalDocumentType.eula.assetPathFor('he'),
        LegalDocumentType.eula.assetPath,
      );
    });

    test(
      'the repository falls back to English when a file is missing',
      () async {
        final repo = LegalDocumentsRepository(
          assetBundle: _FileBundle({
            'assets/legal/terms-of-service.md': 'English',
          }),
        );
        final content = await repo.loadPreferredContent(
          LegalDocumentType.termsOfService,
          languageCode: 'he',
        );
        expect(content.markdown, 'English');
      },
    );

    test('the repository reads the bundled translation', () async {
      final repo = LegalDocumentsRepository(assetBundle: _FileBundle());
      final he = await repo.loadPreferredContent(
        LegalDocumentType.termsOfService,
        languageCode: 'he',
      );
      expect(he.markdown, contains('הנוסח המחייב הוא הנוסח האנגלי'));
      final en = await repo.loadPreferredContent(
        LegalDocumentType.termsOfService,
        languageCode: 'en',
      );
      expect(en.markdown, contains('## In short'));
    });

    for (final lang in ['he', 'de']) {
      testWidgets('the view shows the $lang text in a $lang app', (
        tester,
      ) async {
        final repo = LegalDocumentsRepository(assetBundle: _FileBundle());
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(lang),
            supportedLocales: [Locale(lang)],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: RepositoryProvider.value(
              value: repo,
              child: const Scaffold(
                body: SingleChildScrollView(
                  child: LegalDocumentView(
                    document: LegalDocumentType.privacyNotice,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
        final expected = lang == 'he' ? 'יומני אבטחה' : 'Sicherheitsprotokolle';
        expect(find.textContaining(expected), findsWidgets);
      });
    }
  });
}
