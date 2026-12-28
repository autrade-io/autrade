// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_ui_kit/komodo_ui_kit.dart';
import 'package:web_dex/shared/widgets/copied_text.dart';
import 'package:web_dex/shared/widgets/ltr_value.dart';
import 'package:web_dex/shared/widgets/truncate_middle_text.dart';
import 'package:web_dex/views/wallet/common/address_text.dart';

const _address = '0xA1b2C3d4E5f60718293a4B5c6D7e8F9012345678';

Widget _rtl(Widget child) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Center(child: SizedBox(width: 600, child: child)),
    ),
  ),
);

/// Every RichText under [finder] that draws part of [value] is laid out left
/// to right.
void _expectLtr(WidgetTester tester, String value) {
  final paragraphs = tester
      .renderObjectList<RenderParagraph>(find.byType(RichText))
      .where((p) {
        final plain = p.text.toPlainText().replaceAll('\u2026', '');
        return plain.isNotEmpty && value.contains(plain);
      })
      .toList();
  expect(paragraphs, isNotEmpty, reason: 'no text drew $value');
  for (final p in paragraphs) {
    expect(p.textDirection, TextDirection.ltr, reason: p.text.toPlainText());
  }
}

/// Lets the scrolling text's timer run out before the test ends.
Future<void> _finishScroll(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void testLtrValues() {
  testWidgets('a split address keeps its start on the left in Hebrew', (
    tester,
  ) async {
    await tester.pumpWidget(_rtl(const TruncatedMiddleText(_address)));
    final start = find.text(_address.substring(0, _address.length - 5));
    final end = find.text(_address.substring(_address.length - 5));
    expect(start, findsOneWidget);
    expect(end, findsOneWidget);
    expect(
      tester.getTopLeft(start).dx,
      lessThan(tester.getTopLeft(end).dx),
      reason: 'the end of the address was drawn before its start',
    );
    _expectLtr(tester, _address);
  });

  testWidgets('a short id stays left to right in Hebrew', (tester) async {
    await tester.pumpWidget(_rtl(const TruncatedMiddleText('b913e')));
    _expectLtr(tester, 'b913e');
  });

  testWidgets('wallet address text is left to right in Hebrew', (tester) async {
    await tester.pumpWidget(_rtl(const AddressText(address: _address)));
    _expectLtr(tester, _address);
    await tester.pumpWidget(
      _rtl(const AddressText(address: _address, isTruncated: true)),
    );
    await tester.pump();
    final short = tester
        .renderObjectList<RenderParagraph>(find.byType(RichText))
        .firstWhere((p) => p.text.toPlainText().startsWith('0xA1b'));
    expect(short.textDirection, TextDirection.ltr);
    await _finishScroll(tester);
  });

  testWidgets('copy boxes show hashes and addresses left to right', (
    tester,
  ) async {
    for (final truncated in [false, true]) {
      await tester.pumpWidget(
        _rtl(CopiedText(copiedValue: _address, isTruncated: truncated)),
      );
      _expectLtr(tester, _address);
      await tester.pumpWidget(
        _rtl(CopiedTextV2(copiedValue: _address, isTruncated: truncated)),
      );
      _expectLtr(tester, _address);
    }
    await _finishScroll(tester);
  });

  testWidgets('an address field types left to right in Hebrew', (tester) async {
    await tester.pumpWidget(
      _rtl(const UiTextFormField(textDirection: TextDirection.ltr)),
    );
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.textDirection, TextDirection.ltr);
  });

  test('a value inside a sentence is wrapped to read left to right', () {
    expect(ltrIsolate('m/44/60'), '\u2066m/44/60\u2069');
  });

  // Each screen that shows an address, transaction id, hash or derivation
  // path, with the mark that keeps it left to right there.
  const screens = <String, List<String>>{
    'lib/shared/widgets/truncate_middle_text.dart': ['TextDirection.ltr'],
    'lib/shared/widgets/copied_text.dart': ['LtrValue('],
    'lib/shared/widgets/copyable_address_dialog.dart': ['TextDirection.ltr'],
    'lib/views/wallet/common/address_text.dart': [
      'TextDirection.ltr',
      'LtrValue(',
    ],
    'lib/views/wallet/wallet_page/common/expandable_coin_list_item.dart': [
      'LtrValue(',
    ],
    'lib/views/wallet/wallet_page/wallet_main/active_coins_list.dart': [
      'ltrIsolate(pubkey.derivationPath!)',
      'TextDirection.ltr',
    ],
    'lib/views/wallet/wallet_page/common/expandable_private_key_list.dart': [
      'Expanded(child: LtrValue(child: value))',
    ],
    'lib/views/wallet/coin_details/transactions/transaction_list_item.dart': [
      'LtrValue(',
    ],
    'lib/views/wallet/coin_details/withdraw_form/widgets/fill_form/fields/fill_form_recipient_address.dart':
        ['TextDirection.ltr'],
    'lib/views/dex/entity_details/swap/swap_recover_button.dart': [
      'ltrIsolate(',
    ],
    'lib/views/fiat/address_bar.dart': ['TextDirection.ltr'],
    'lib/views/settings/widgets/security_settings/unban_pubkeys_dialog.dart': [
      'TextDirection.ltr',
    ],
    'lib/views/autrade_info/fees_info_page.dart': ['TextDirection.ltr'],
    'lib/views/autrade_info/au_discount_page.dart': ['TextDirection.ltr'],
    'lib/views/wallet/wallet_page/common/au_coin_row.dart': ['\\u2066'],
    'lib/views/nfts/nft_transactions/desktop/widgets/nft_txn_desktop_card.dart':
        ['TextDirection.ltr'],
    'lib/views/nfts/details_page/withdraw/nft_withdraw_form.dart': [
      'TextDirection.ltr',
    ],
    'sdk/packages/komodo_ui/lib/src/core/helpers/address_select_helper.dart': [
      'TextDirection.ltr',
    ],
    'sdk/packages/komodo_ui/lib/src/core/inputs/address_select_input.dart': [
      'TextDirection.ltr',
    ],
    'sdk/packages/komodo_ui/lib/src/defi/asset/crypto_asset_card.dart': [
      'TextDirection.ltr',
    ],
    'sdk/packages/komodo_ui/lib/src/defi/withdraw/recipient_address_field.dart':
        ['TextDirection.ltr'],
  };

  test('every screen that shows addresses keeps them left to right', () {
    for (final entry in screens.entries) {
      final source = File(entry.key).readAsStringSync();
      for (final mark in entry.value) {
        expect(source.contains(mark), isTrue, reason: '${entry.key}: $mark');
      }
    }
  });

  test('no address is split into parts outside the left-to-right widget', () {
    // A Row of two Texts made from one value with substring is how an
    // address got its parts swapped. Only TruncatedMiddleText may do that.
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('truncate_middle_text.dart')) continue;
      final s = f.readAsStringSync();
      final re = RegExp(
        r'Text\(\s*\w+(?:\.\w+)*\.substring\(0,[^\n]*\n(?:[^\n]*\n){0,12}?\s*Text\(\s*\w+(?:\.\w+)*\.substring\(',
      );
      if (re.hasMatch(s)) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });
}
