import 'attribution_env.dart';
import 'net_endpoints.dart';

// ===================================================================
// chaos_facade — single read-only entry point for runtime config
// ===================================================================
// Consumers should depend on this facade rather than reaching into
// individual env files. That way, if we ever swap obfuscation
// strategy or split env across multiple sources, callers don't move.
// ===================================================================

class ChaosFacade {
  ChaosFacade._();

  // ── Identity (also baked into android/app/build.gradle.kts).
  static const String bundleId = 'com.volcanochaos.chaosmelt';
  static const String storeId = 'com.volcanochaos.chaosmelt';
  static const String appName = 'VolcanoChaos';

  // iOS App Store numeric id — unused on Android-only builds.
  static const String iosStoreId = '';

  // ── Public web surface (real, indexable URLs).
  static const String siteUrl = 'https://vollcanochaos.com';
  static const String privacyPolicyUrl =
      'https://vollcanochaos.com/privacy-policy.html';
  static const String supportUrl = 'https://vollcanochaos.com/support.html';

  // ── Server endpoints (decoded lazily).
  static String get configEndpoint => chaosConfigEndpoint();

  static String gcdEndpoint(String appId, String deviceUid) =>
      chaosGcdEndpoint(appId, deviceUid);

  // ── Attribution credentials.
  static String get appsFlyerKey => chaosAppsFlyerKey();
  static String get firebaseSenderId => chaosFirebaseSenderId();

  // ── Timing knobs — chosen to differ from sibling projects.
  /// How long we wait before retrying a false-organic via GCD.
  static const Duration gcdRetryDelay = Duration(seconds: 6);

  /// First-launch attribution wait budget.
  static const Duration coldAttributionBudget = Duration(seconds: 28);

  /// Warm-launch attribution wait budget.
  static const Duration warmAttributionBudget = Duration(seconds: 9);

  /// Deep-link wait budget.
  static const Duration deepLinkBudget = Duration(seconds: 6);

  /// How long the user must wait before the notification-permission
  /// promo screen is allowed to appear again after a Skip.
  static const int notificationSkipCooldownSeconds = 3 * 24 * 60 * 60;
}
