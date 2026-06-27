import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'chaos_vault.dart';
import 'magma_http_fleet.dart';

// ===================================================================
// ember_push_pipeline — Firebase Messaging + local presentation
// ===================================================================
// Wiring map:
//   • main.dart calls `Firebase.initializeApp()` once, and immediately
//     registers `emberBackgroundIsolate` via
//     `FirebaseMessaging.onBackgroundMessage(...)` — this MUST happen
//     before runApp(), otherwise killed-state pushes are silently
//     dropped by the OS dispatcher.
//   • Splash calls `EmberPushPipeline.ignite()` once it has the vault
//     wired up. ignite() is idempotent and tolerant of an unprovisioned
//     Firebase project (it just no-ops in that case).
//   • Splash also calls `requestPermissionSilently()` in native flow
//     so users who never see the styled permission promo still get
//     the system POST_NOTIFICATIONS prompt at first launch.
//
// Message routes:
//   1. Cold tap (`getInitialMessage`) → persisted via writeBootPortalUrl.
//   2. Warm tap (`onMessageOpenedApp`) → fired via onPortalUrl callback;
//      NOT persisted (next launch uses the live config endpoint).
//   3. Foreground arrival (`onMessage`) → rendered via
//      flutter_local_notifications with a monochrome status-bar icon
//      and BigPicture style when the message carries an image.
//
// OS-denied lock:
//   If the system dialog comes back denied, `vault.lockNotifOs()` is
//   stamped so the styled permission promo never shows again
//   (Android refuses to re-show the system dialog anyway).
// ===================================================================

/// Top-level entry point referenced from `main.dart`. Must remain top
/// level + annotated, because Firebase invokes it from a brand-new
/// Dart isolate without any application context.
@pragma('vm:entry-point')
Future<void> emberBackgroundIsolate(RemoteMessage message) async {
  // Make sure Firebase is up in the background isolate before any
  // plugin call (it lives in a different VM, not the main one).
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Even without re-init, the OS will still render the tray banner
    // out of the FCM "notification" payload — nothing else for us to do.
  }
}

class EmberPushPipeline {
  static const String androidChannelId = 'vc_chaos_push_channel';
  static const String androidChannelName = 'VolcanoChaos · alerts';
  static const String androidIcon = '@drawable/ic_chaos_flame';

  final ChaosVault _vault;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  FirebaseMessaging? _fcm;
  String? _token;
  bool _started = false;

  EmberPushPipeline(this._vault);

  String? get token => _token;

  void Function(String url)? onPortalUrl;
  void Function(String token)? onTokenRotation;

  Future<void> ignite() async {
    if (_started) return;
    _started = true; // mark first — we want partial wiring even on errors.

    // (1) Local notifications + channel — these are useful even if
    // Firebase is unreachable, so do them first and in isolation.
    await _safe('prepareLocal', _prepareLocal);

    // (2) Firebase Messaging instance. Firebase itself is initialised
    // in main.dart; we just grab the singleton here.
    try {
      _fcm = FirebaseMessaging.instance;
    } catch (e, s) {
      _log('FCM.instance failed: $e\n$s');
      return;
    }

    // (3) Required on iOS / Android 13+ to ensure FCM can render.
    // We don't request the system permission here — that would steal
    // the styled promo screen's role. We only enable auto-init so
    // tokens are issued.
    try {
      await _fcm!.setAutoInitEnabled(true);
    } catch (e) {
      _log('setAutoInitEnabled failed: $e');
    }

    // (4) Listeners. Register BEFORE getToken() — otherwise pushes
    // that arrive while we're still resolving the token (rare but
    // possible) get dropped.
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_onWarmResume);

    // (5) Foreground presentation options (iOS; harmless on Android).
    try {
      await _fcm!.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      _log('setForegroundNotificationPresentationOptions failed: $e');
    }

    // (6) Token. May be null on the very first launch; we log it and
    // rely on onTokenRefresh to back-fill.
    try {
      _token = await _fcm!.getToken();
      _log('FCM token = ${_token ?? "<null>"}');
    } catch (e, s) {
      _log('getToken failed: $e\n$s');
    }
    _fcm!.onTokenRefresh.listen((next) {
      _token = next;
      _log('FCM token rotated = $next');
      onTokenRotation?.call(next);
    });

    // (7) Cold-start tap that woke the app — persist URL so splash
    // can route to the portal on the next frame.
    try {
      final initial = await _fcm!.getInitialMessage();
      if (initial != null) {
        await _onColdStart(initial);
      }
    } catch (e) {
      _log('getInitialMessage failed: $e');
    }
  }

  Future<void> _prepareLocal() async {
    const androidInit = AndroidInitializationSettings(androidIcon);
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _local.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onLocalTap,
    );

    if (Platform.isAndroid) {
      final androidPlugin = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      // Channel matches AndroidManifest's
      // `default_notification_channel_id` meta-data verbatim. Without
      // that match, FCM uses an unknown channel and drops banners on
      // Android 8+.
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          androidChannelId,
          androidChannelName,
          description: 'Bonuses and special offers',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );
    }
  }

  /// Asks the OS for notification permission. Returns true on grant.
  /// On Android 13+ this is the system POST_NOTIFICATIONS dialog;
  /// on older Androids it returns "authorized" immediately.
  Future<bool> requestPermission() async {
    final fcm = _fcm;
    if (fcm == null) return false;

    NotificationSettings result;
    try {
      result = await fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
    } catch (e) {
      _log('requestPermission threw: $e');
      return false;
    }

    final granted =
        result.authorizationStatus == AuthorizationStatus.authorized ||
            result.authorizationStatus == AuthorizationStatus.provisional;
    await _vault.writeNotifGranted(granted);
    if (!granted && result.authorizationStatus == AuthorizationStatus.denied) {
      await _vault.lockNotifOs();
    }
    return granted;
  }

  /// Same as [requestPermission] but won't surface the styled flow's
  /// state — used by the native (offline) flow so reviewers and
  /// organic users still get the system prompt on first launch.
  Future<void> requestPermissionSilently() async {
    if (_vault.isNotifGranted() || _vault.isNotifOsLocked()) return;
    await requestPermission();
  }

  // ── message routes ──────────────────────────────────────────────

  Future<void> _onColdStart(RemoteMessage message) async {
    final url = _readPortalUrl(message);
    if (url == null) return;
    await _vault.writeBootPortalUrl(url);
  }

  void _onWarmResume(RemoteMessage message) {
    final url = _readPortalUrl(message);
    if (url == null) return;
    onPortalUrl?.call(url);
  }

  Future<void> _onForeground(RemoteMessage message) async {
    _log('onMessage data=${message.data} notification='
        '${message.notification?.title}');
    if (!Platform.isAndroid) return; // iOS shows banners natively.

    // We accept either a notification-payload push (title/body live
    // in `notification`) or a data-only push (where the sender packed
    // everything into `data`). Without this fallback, data-only
    // campaigns wouldn't render anything in the foreground.
    String? title = message.notification?.title;
    String? body = message.notification?.body;
    title ??= message.data['title'] as String?;
    body ??= message.data['body'] as String?;
    if (title == null && body == null) return;

    AndroidNotificationDetails? android;
    final imageUrl = message.notification?.android?.imageUrl ??
        message.data['image'] as String? ??
        message.data['imageUrl'] as String?;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      final bytes = await _downloadImage(imageUrl);
      if (bytes != null) {
        android = AndroidNotificationDetails(
          androidChannelId,
          androidChannelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: androidIcon,
          styleInformation: BigPictureStyleInformation(
            ByteArrayAndroidBitmap(bytes),
            largeIcon:
                const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          ),
        );
      }
    }
    android ??= const AndroidNotificationDetails(
      androidChannelId,
      androidChannelName,
      importance: Importance.high,
      priority: Priority.high,
      icon: androidIcon,
    );

    final payload =
        message.data.isEmpty ? null : jsonEncode(message.data);

    await _local.show(
      message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
      title,
      body,
      NotificationDetails(android: android),
      payload: payload,
    );
  }

  void _onLocalTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    try {
      final raw = jsonDecode(payload);
      if (raw is! Map) return;
      final url = raw['url'];
      if (url is String && url.isNotEmpty) onPortalUrl?.call(url);
    } catch (_) {
      // Malformed payload — drop silently.
    }
  }

  String? _readPortalUrl(RemoteMessage message) {
    final url = message.data['url'];
    if (url is String && url.isNotEmpty) return url;
    return null;
  }

  Future<Uint8List?> _downloadImage(String url) async {
    try {
      final res = await magmaHttpFleet
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) return res.bodyBytes;
    } catch (_) {
      // Ignore.
    }
    return null;
  }

  // ── plumbing ────────────────────────────────────────────────────

  Future<void> _safe(String label, Future<void> Function() body) async {
    try {
      await body();
    } catch (e, s) {
      _log('$label failed: $e\n$s');
    }
  }

  void _log(String message) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[EmberPush] $message');
    }
  }
}
