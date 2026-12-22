import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:feedback/feedback.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/services/feedback/feedback_service.dart';
import 'package:web_dex/services/feedback/providers/autrade_report_provider.dart';
import 'package:web_dex/shared/screenshot/screenshot_sensitivity.dart';

/// 1x1 transparent PNG, sent in place of a screenshot of a sensitive screen.
final Uint8List _blankPng = Uint8List.fromList(const <int>[
  137,
  80,
  78,
  71,
  13,
  10,
  26,
  10,
  0,
  0,
  0,
  13,
  73,
  72,
  68,
  82,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  1,
  8,
  6,
  0,
  0,
  0,
  31,
  21,
  196,
  137,
  0,
  0,
  0,
  10,
  73,
  68,
  65,
  84,
  120,
  156,
  99,
  96,
  0,
  0,
  0,
  2,
  0,
  1,
  226,
  33,
  185,
  120,
  0,
  0,
  0,
  0,
  73,
  69,
  78,
  68,
  174,
  66,
  96,
  130,
]);

extension BuildContextShowFeedback on BuildContext {
  /// Opens the report window: a screenshot the user can draw on, and a form
  /// for a bug report or a suggestion. In a build with no report service it
  /// says so instead.
  void showFeedback() {
    final feedbackService = FeedbackService.create();
    if (feedbackService == null) {
      _showReportUnavailable(this);
      return;
    }

    BetterFeedback.of(this).show((feedback) async {
      await Future.delayed(const Duration(milliseconds: 500));
      void fail(String text) {
        final theme = Theme.of(this);
        ScaffoldMessenger.of(this).showSnackBar(
          SnackBar(
            content: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
            backgroundColor: theme.colorScheme.errorContainer,
          ),
        );
      }

      try {
        // A screen marked screenshot-sensitive (the recovery phrase, for
        // example) is never sent: a blank picture goes in its place.
        final UserFeedback sanitized = isScreenshotSensitive
            ? UserFeedback(
                text: feedback.text,
                extra: feedback.extra,
                screenshot: _blankPng,
              )
            : feedback;

        final success = await feedbackService.handleFeedback(sanitized);
        if (success) {
          BetterFeedback.of(this).hide();
          ScaffoldMessenger.of(this).showSnackBar(
            SnackBar(
              content: Text(LocaleKeys.auiReportSent.tr()),
              duration: const Duration(seconds: 5),
            ),
          );
        } else {
          fail(LocaleKeys.feedbackError.tr());
        }
      } on AutradeReportError catch (e) {
        fail(reportErrorText(e));
      } catch (e) {
        debugPrint('Error submitting report: $e');
        fail(LocaleKeys.feedbackError.tr());
      }
    });
  }

  bool get isFeedbackAvailable =>
      FeedbackService.create()?.isAvailable ?? false;
}

Future<void> _showReportUnavailable(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('report-unavailable'),
      title: Text(LocaleKeys.auiReportTitle.tr()),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(LocaleKeys.auiReportNotAvailable.tr()),
          const SizedBox(height: 12),
          Text(
            LocaleKeys.auiReportSeedWarning.tr(),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.close.tr()),
        ),
      ],
    ),
  );
}
