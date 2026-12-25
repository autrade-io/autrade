import 'dart:async';

import 'package:flutter/services.dart';
import 'package:web_dex/services/legal_documents/legal_document.dart';
import 'package:web_dex/services/storage/base_storage.dart';

/// Loads the legal documents bundled with the app.
///
/// AuTrade only shows the documents that ship with the published code, so
/// what a user reads always matches the open-source release. Nothing is
/// fetched from a remote repository at runtime.
class LegalDocumentsRepository {
  LegalDocumentsRepository({
    // Kept so existing call sites keep compiling.
    // ignore: avoid_unused_constructor_parameters
    BaseStorage? storage,
    AssetBundle? assetBundle,
    // ignore: avoid_unused_constructor_parameters
    Object? httpClient,
  }) : _assetBundle = assetBundle ?? rootBundle;

  final AssetBundle _assetBundle;

  /// The document in [languageCode] when a translation ships with the app,
  /// otherwise the English document.
  Future<LegalDocumentContent> loadPreferredContent(
    LegalDocumentType document, {
    String? languageCode,
  }) async {
    final localized = document.assetPathFor(languageCode);
    String bundled;
    try {
      bundled = await _assetBundle.loadString(localized);
    } catch (_) {
      if (localized == document.assetPath) rethrow;
      bundled = await _assetBundle.loadString(document.assetPath);
    }
    return LegalDocumentContent(
      markdown: bundled,
      source: LegalDocumentSource.bundledAsset,
    );
  }

  /// There is no remote copy to refresh from.
  Future<LegalDocumentContent?> refreshFromRemote(
    LegalDocumentType document,
  ) async => null;

  void dispose() {}
}
