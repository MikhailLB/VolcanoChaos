import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dto/chaos_route_mode.dart';

// ===================================================================
// chaos_vault — Persistent state holder
// ===================================================================
// Two backing stores:
//   * SharedPreferences for ordinary flags (route mode, cooldowns,
//     permission grant memo).
//   * FlutterSecureStorage for URLs that should not be casually
//     readable from device backups or rooted-phone exports.
//
// Layout reasoning:
//   * Storage keys are short, opaque and project-unique (different
//     fingerprint from sibling builds).
//   * `consumeBootPortalUrl` deletes after read — the one-shot push
//     URL must not survive into the next launch (next launch uses
//     the live config verdict).
// ===================================================================

class ChaosVault {
  static const _kRouteMode = 'vc.routeMode';
  static const _kPortalUrl = 'vc.portalUrl';
  static const _kPortalExpires = 'vc.portalExpires';
  static const _kPushBootUrl = 'vc.pushBootUrl';
  static const _kNotifGrantedRecord = 'vc.notifGrant';
  static const _kNotifOsLocked = 'vc.notifOsLocked';
  static const _kNotifCooldownUntil = 'vc.notifCooldownUntil';

  late SharedPreferences _flags;
  // FlutterSecureStorage now defaults to its modern Android backend;
  // explicit `encryptedSharedPreferences` is deprecated in v10+.
  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  Future<void> awake() async {
    _flags = await SharedPreferences.getInstance();
  }

  // ───── route mode ──────────────────────────────────────────────

  ChaosRouteMode readRouteMode() {
    return ChaosRouteMode.parse(_flags.getString(_kRouteMode));
  }

  Future<void> writeRouteMode(ChaosRouteMode mode) async {
    await _flags.setString(_kRouteMode, mode.serialise());
  }

  // ───── portal url (secure) ─────────────────────────────────────

  Future<String?> readPortalUrl() => _secure.read(key: _kPortalUrl);

  Future<void> writePortalUrl(String url) =>
      _secure.write(key: _kPortalUrl, value: url);

  int? readPortalExpiresEpoch() => _flags.getInt(_kPortalExpires);

  Future<void> writePortalExpires(int epochSeconds) =>
      _flags.setInt(_kPortalExpires, epochSeconds);

  bool isPortalExpired() {
    final expiry = readPortalExpiresEpoch();
    if (expiry == null) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now >= expiry;
  }

  // ───── one-shot push boot URL ──────────────────────────────────

  Future<String?> peekBootPortalUrl() => _secure.read(key: _kPushBootUrl);

  Future<void> writeBootPortalUrl(String url) =>
      _secure.write(key: _kPushBootUrl, value: url);

  Future<void> clearBootPortalUrl() => _secure.delete(key: _kPushBootUrl);

  /// Read once, then drop. Returns null if no push URL was waiting.
  Future<String?> consumeBootPortalUrl() async {
    final url = await peekBootPortalUrl();
    if (url != null) {
      await clearBootPortalUrl();
    }
    return url;
  }

  // ───── notification permission state ───────────────────────────

  bool isNotifGranted() => _flags.getBool(_kNotifGrantedRecord) ?? false;

  Future<void> writeNotifGranted(bool granted) =>
      _flags.setBool(_kNotifGrantedRecord, granted);

  /// True once the OS-level dialog was denied — Android forbids us
  /// from asking again, so the promo screen would be a dead end.
  bool isNotifOsLocked() => _flags.getBool(_kNotifOsLocked) ?? false;

  Future<void> lockNotifOs() =>
      _flags.setBool(_kNotifOsLocked, true);

  int? notifCooldownUntil() => _flags.getInt(_kNotifCooldownUntil);

  Future<void> scheduleNotifCooldown(int epochSeconds) =>
      _flags.setInt(_kNotifCooldownUntil, epochSeconds);

  /// Single source of truth used by the splash router.
  bool shouldOfferNotifPrompt() {
    if (isNotifGranted()) return false;
    if (isNotifOsLocked()) return false;
    final until = notifCooldownUntil();
    if (until == null) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now >= until;
  }
}
