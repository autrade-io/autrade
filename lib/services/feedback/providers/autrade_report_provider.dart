import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web_dex/services/feedback/feedback_provider.dart';

/// Sends a bug report or suggestion to AuTrade's own report service
/// (`tools/au-report`), which forwards it by email to the developers.
///
/// The service is AuTrade's Cloudflare Worker (`tools/au-report-worker`) at
/// [defaultEndpoint]. A build can point elsewhere with
/// `--dart-define=AUTRADE_REPORT_URL=https://.../v1/report`, or turn reports
/// off with an empty value; the app then says reports cannot be sent.
class AutradeReportProvider implements FeedbackProvider {
  AutradeReportProvider({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();

  factory AutradeReportProvider.fromEnvironment() => AutradeReportProvider(
    endpoint: const String.fromEnvironment(
      'AUTRADE_REPORT_URL',
      defaultValue: defaultEndpoint,
    ),
  );

  /// AuTrade's own report service.
  static const String defaultEndpoint = 'https://report.autrade.io/v1/report';

  final String endpoint;
  final http.Client _client;

  @override
  bool get isAvailable => endpoint.startsWith('https://');

  /// The report types the service takes, by the app's form type name.
  static const Map<String, String> serviceTypes = {
    'bugReport': 'bug_report',
    'featureRequest': 'suggestion',
  };

  /// The JSON body the service expects. Only these fields are sent.
  static Map<String, dynamic> body({
    required String description,
    required Uint8List screenshot,
    required String type,
    required Map<String, dynamic> metadata,
  }) {
    final email = metadata['contactDetails'];
    return {
      'type': serviceTypes[type] ?? 'bug_report',
      'text': description,
      if (email is String && email.trim().isNotEmpty) 'email': email.trim(),
      'meta': {
        for (final key in const [
          'app_version',
          'build',
          'commit',
          'platform',
          'browser',
          'language',
          'screen',
          'timestamp',
        ])
          if (metadata[key] != null) key: '${metadata[key]}',
      },
      if (screenshot.isNotEmpty)
        'screenshot_png_base64': base64Encode(screenshot),
    };
  }

  @override
  Future<void> submitFeedback({
    required String description,
    required Uint8List screenshot,
    required String type,
    required Map<String, dynamic> metadata,
  }) async {
    final response = await _client
        .post(
          Uri.parse(endpoint),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(
            body(
              description: description,
              screenshot: screenshot,
              type: type,
              metadata: metadata,
            ),
          ),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      String? code;
      try {
        code = (jsonDecode(response.body) as Map)['error'] as String?;
      } catch (_) {}
      throw AutradeReportError(response.statusCode, code);
    }
  }
}

/// The service refused or failed a report. [code] is its error code, such
/// as `rate_limited` or `looks_secret`.
class AutradeReportError implements Exception {
  const AutradeReportError(this.status, this.code);

  final int status;
  final String? code;

  @override
  String toString() => 'AutradeReportError($status, $code)';
}
