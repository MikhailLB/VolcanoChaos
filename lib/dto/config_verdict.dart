// ===================================================================
// config_verdict — Parsed response from the config endpoint
// ===================================================================
// Wire format:
//   { "ok": true|false, "url": "https://...", "expires": 1689002181,
//     "message": "..." }
//
// "url" is only meaningful when "ok" is true. "expires" is a Unix
// seconds timestamp; we still surface saved URLs after expiry so a
// transient backend outage doesn't leave the user staring at nothing.
// ===================================================================

class ConfigVerdict {
  final bool approved;
  final String? portalUrl;
  final String? note;
  final int? expiresEpochSeconds;

  const ConfigVerdict({
    required this.approved,
    this.portalUrl,
    this.note,
    this.expiresEpochSeconds,
  });

  factory ConfigVerdict.fromJson(Map<String, dynamic> raw) {
    return ConfigVerdict(
      approved: raw['ok'] == true,
      portalUrl: raw['url'] is String ? raw['url'] as String : null,
      note: raw['message'] is String ? raw['message'] as String : null,
      expiresEpochSeconds: raw['expires'] is int ? raw['expires'] as int : null,
    );
  }

  factory ConfigVerdict.failure(String reason) => ConfigVerdict(
        approved: false,
        note: reason,
      );

  bool get hasUrl => approved && (portalUrl?.isNotEmpty ?? false);
}
