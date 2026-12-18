class AnalyticsSettings {
  const AnalyticsSettings({required this.isSendAllowed});

  static AnalyticsSettings initial() {
    // AuTrade sends no analytics; the setting stays off.
    return const AnalyticsSettings(isSendAllowed: false);
  }

  final bool isSendAllowed;

  AnalyticsSettings copyWith({bool? isSendAllowed}) {
    return AnalyticsSettings(
      isSendAllowed: isSendAllowed ?? this.isSendAllowed,
    );
  }

  static AnalyticsSettings fromJson(Map<String, dynamic>? json) {
    // AuTrade sends no analytics, whatever an older saved setting says.
    return AnalyticsSettings.initial();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'send_allowed': isSendAllowed,
      };
}
