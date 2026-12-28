// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

/// Platform files that name the app or its id.
const _platformFiles = [
  'android/app/build.gradle',
  'android/app/src/main/java/io/autrade/app/MainActivity.java',
  'ios/Runner.xcodeproj/project.pbxproj',
  'macos/Runner.xcodeproj/project.pbxproj',
  'macos/Runner/Configs/AppInfo.xcconfig',
  'macos/Podfile',
  'linux/CMakeLists.txt',
  'linux/AuTrade.desktop',
  'linux/my_application.cc',
  'windows/CMakeLists.txt',
  'windows/runner/Runner.rc',
  'windows/runner/main.cpp',
  'contrib/make-dmg.sh',
  'contrib/test-sign-timestamp.sh',
  'contrib/README.md',
];

void testAppIdentity() {
  group('app identity before publishing', () {
    test('every platform uses the AuTrade id io.autrade.app', () {
      final gradle = _read('android/app/build.gradle');
      expect(gradle, contains("namespace 'io.autrade.app'"));
      expect(gradle, contains('applicationId "io.autrade.app"'));
      expect(
        _read('android/app/src/main/java/io/autrade/app/MainActivity.java'),
        startsWith('package io.autrade.app;'),
      );
      for (final p in [
        'ios/Runner.xcodeproj/project.pbxproj',
        'macos/Runner.xcodeproj/project.pbxproj',
      ]) {
        expect(
          _read(p),
          contains('PRODUCT_BUNDLE_IDENTIFIER = io.autrade.app;'),
          reason: p,
        );
      }
      expect(
        _read('macos/Runner/Configs/AppInfo.xcconfig'),
        contains('PRODUCT_BUNDLE_IDENTIFIER = io.autrade.app'),
      );
      expect(
        _read('linux/CMakeLists.txt'),
        contains('set(APPLICATION_ID "io.autrade.app")'),
      );
      expect(_read('linux/CMakeLists.txt'), contains('"AuTrade"'));
      expect(_read('windows/CMakeLists.txt'), contains('"autrade"'));
    });

    test('no upstream app id, name or signing team is left', () {
      final old = RegExp(
        r'gleecdex|com\.gleec|Gleec DEX|B52ZCS7TMQ',
        caseSensitive: false,
      );
      for (final p in _platformFiles) {
        expect(old.hasMatch(_read(p)), isFalse, reason: p);
      }
      expect(
        Directory('android/app/src/main/java/com/gleec').existsSync(),
        isFalse,
      );
      expect(File('linux/GleecDEX.desktop').existsSync(), isFalse);
    });

    test('the binary copyright keeps the upstream line and adds AuTrade', () {
      for (final p in [
        'macos/Runner/Configs/AppInfo.xcconfig',
        'windows/runner/Runner.rc',
      ]) {
        final s = _read(p);
        expect(s, contains('2025 GLEEC'), reason: p);
        expect(s, contains('2027 AuTrade.io contributors'), reason: p);
        expect(s, isNot(contains('All rights reserved')), reason: p);
      }
    });

    test('the upstream team\'s internal QA and planning notes are gone', () {
      for (final p in [
        'automated_testing/gleec-qa-architecture.md',
        'automated_testing/gleec-qa-evaluation.md',
        'automated_testing/GLEEC_WALLET_MANUAL_TEST_CASES.md',
        'docs/POLISH_ISSUES_GAME_PLAN.md',
        'docs/QA_TEST_CASE_GENERATION_PROMPT.md',
        'docs/SDK_APP_FULL_DIFF_REVIEW_PROMPT.md',
      ]) {
        expect(File(p).existsSync(), isFalse, reason: p);
      }
    });

    test('attribution and the upstream history stay', () {
      expect(_read('assets/legal/COPYRIGHT.txt'), contains('Gleec'));
      expect(_read('NOTICE'), contains('Gleec'));
      expect(
        File('docs/upstream/GLEEC_WALLET_CHANGELOG.md').existsSync(),
        isTrue,
      );
      expect(_read('docs/AUTRADE.md'), contains('Gleec Wallet'));
    });

    test('developer docs name AuTrade, not the upstream app', () {
      for (final p in [
        'docs/PROJECT_SETUP.md',
        'docs/CLONE_REPOSITORY.md',
        'docs/BUILD_SECURITY_ADVISORY.md',
        'docs/INSTALL_FLUTTER.md',
        'docs/SDK_SUBMODULE_MANAGEMENT.md',
        'docs/CODE_OF_CONDUCT.md',
      ]) {
        final s = _read(p);
        expect(s, isNot(contains('Gleec Wallet')), reason: p);
        expect(s, isNot(contains('gleec-wallet')), reason: p);
        expect(s, isNot(contains('gleec.com')), reason: p);
      }
      expect(
        File('.docker/komodo-wallet-android.dockerfile').existsSync(),
        isTrue,
      );
      expect(
        _read('docs/BUILD_RELEASE.md'),
        contains('.docker/komodo-wallet-android.dockerfile'),
      );
    });
  });
}
