import 'package:easy_localization/easy_localization.dart';
import 'package:feedback/feedback.dart';
import 'package:flutter/foundation.dart';
import 'package:komodo_defi_types/komodo_defi_type_utils.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';

import 'package:web_dex/services/feedback/feedback_provider.dart';
import 'package:web_dex/services/feedback/providers/autrade_report_provider.dart';
import 'package:web_dex/services/feedback/providers/debug_console_feedback_provider.dart';

export 'feedback_ui_extension.dart';

/// Sends a bug report or suggestion from the in-app report window.
///
/// Reports go only to AuTrade's own report service. What is sent: the text,
/// the screenshot (the user can draw over it first), an email address if the
/// user gives one, and the app version, platform and language. No wallet
/// name, address, balance, key or log is sent.
class FeedbackService {
  final FeedbackProvider provider;

  const FeedbackService({required this.provider});

  /// The report service set for this build, or null when there is none.
  static FeedbackService? create() {
    final FeedbackProvider? provider = [
      AutradeReportProvider.fromEnvironment(),
      // Prints reports to the console in debug builds with no service set.
      if (kDebugMode) DebugConsoleFeedbackProvider(),
    ].firstWhereOrNull((provider) => provider.isAvailable);

    return provider != null ? FeedbackService(provider: provider) : null;
  }

  /// Returns true if reports can be sent from this build.
  bool get isAvailable => provider.isAvailable;

  /// The only technical details a report carries.
  static Future<Map<String, dynamic>> reportMetadata({
    String? contactDetails,
  }) async {
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return {
      if (contactDetails != null) 'contactDetails': contactDetails,
      'app_version': packageInfo.version,
      'build': packageInfo.buildNumber,
      'commit': const String.fromEnvironment(
        'COMMIT_HASH',
        defaultValue: 'unknown',
      ),
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'language': PlatformDispatcher.instance.locale.toLanguageTag(),
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    };
  }

  /// Submits the report. Throws [AutradeReportError] when the service
  /// refuses it, so the caller can say why; returns false on other errors.
  Future<bool> handleFeedback(UserFeedback feedback) async {
    String? contactDetails;
    String? feedbackType;
    String? feedbackText;

    if (feedback.extra != null && feedback.extra is JsonMap) {
      final extras = feedback.extra!;
      contactDetails = extras.valueOrNull<String>('contact_details');
      feedbackType = extras.valueOrNull<String>('feedback_type');
      feedbackText = extras.valueOrNull<String>('feedback_text');
    }

    final metadata = await reportMetadata(contactDetails: contactDetails);

    try {
      await provider.submitFeedback(
        description: (feedbackText ?? feedback.text).trim(),
        screenshot: feedback.screenshot,
        type: feedbackType ?? 'bugReport',
        metadata: metadata,
      );
      return true;
    } on AutradeReportError {
      rethrow;
    } catch (e) {
      // The service could not be reached at all.
      if (kDebugMode) debugPrint('Failed to submit report: $e');
      throw const AutradeReportError(0, 'unreachable');
    }
  }
}

/// Error texts for the codes the report service returns.
String reportErrorText(AutradeReportError e) {
  switch (e.code) {
    case 'rate_limited':
      return LocaleKeys.auiReportErrRateLimited.tr();
    case 'looks_secret':
      return LocaleKeys.auiReportErrSecret.tr();
    case 'busy':
      return LocaleKeys.auiReportErrBusy.tr();
    case 'unreachable':
    case 'not_configured':
    case 'send_failed':
      return LocaleKeys.auiReportErrUnreachable.tr();
    default:
      return LocaleKeys.feedbackError.tr();
  }
}
