// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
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
  /// Sends to [endpoint] with [client] (a new [http.Client] by default).
  AutradeReportProvider({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();

  /// Uses the AUTRADE_REPORT_URL build setting, or [defaultEndpoint].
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

  /// True when the endpoint is an https address; otherwise reports are off.
  @override
  bool get isAvailable => endpoint.startsWith('https://');

  /// The report types the service takes, by the app's form type name.
  static const Map<String, String> serviceTypes = {
    'bugReport': 'bug_report',
    'featureRequest': 'suggestion',
  };

  /// The JSON body the service expects. Only these fields are sent.
  ///
  /// [type] is the app's form type name (see [serviceTypes]); the email comes
  /// from metadata['contactDetails'] and only the listed meta keys are copied.
  /// Security: no wallet data, addresses or logs are part of the body.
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

  /// Posts the report, with a 30-second limit.
  ///
  /// Throws [AutradeReportError] when the service answers with a status other
  /// than 200, and the http client's error or a TimeoutException when it
  /// cannot be reached.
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
  /// [status] is the HTTP status; [code] is null when the answer had none.
  const AutradeReportError(this.status, this.code);

  final int status;
  final String? code;

  /// Shows the status and code, for logs and tests.
  @override
  String toString() => 'AutradeReportError($status, $code)';
}
