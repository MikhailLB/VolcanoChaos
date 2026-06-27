import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import 'package:flutter/foundation.dart';

import '../env/chaos_facade.dart';
import 'magma_http_fleet.dart';

// ===================================================================
// lava_attribution_engine — AppsFlyer SDK orchestration
// ===================================================================
// Responsibilities:
//   1. Initialise the AppsFlyer SDK and register conversion / deep-link
//      callbacks.
//   2. Expose two awaitable signals — first attribution payload and
//      deep-link result — with bounded waits.
//   3. Detect the well-known "Organic on first callback" false
//      positive and re-fetch the real verdict via the GCD endpoint.
//   4. Build the request body for the config endpoint by merging
//      attribution + deep-link + app-open data with the device-side
//      fields the backend requires.
//
// Field-ordering rules (per spec):
//   * Start from the conversion payload and add ALL keys as-is.
//   * Layer deep-link / app-open data with putIfAbsent so attribution
//     wins on collisions.
//   * Force the device-side identifiers last (they always override).
// ===================================================================

class LavaAttributionEngine {
  AppsflyerSdk? _sdk;
  bool _booted = false;

  Map<String, dynamic>? _conversionPayload;
  Map<String, dynamic>? _deepLinkPayload;
  Map<String, dynamic>? _appOpenPayload;

  final Completer<Map<String, dynamic>> _conversionReady = Completer();
  final Completer<void> _deepLinkReady = Completer();

  Future<void> boot() async {
    if (_booted) return;
    _booted = true;

    final options = AppsFlyerOptions(
      afDevKey: ChaosFacade.appsFlyerKey,
      appId: ChaosFacade.iosStoreId,
      showDebug: kDebugMode,
      timeToWaitForATTUserAuthorization: 10,
    );

    _sdk = AppsflyerSdk(options);

    // The SDK casts callbacks to `void Function(dynamic)` at runtime,
    // so we register **synchronous** thunks here and dispatch the
    // real (async) work via `unawaited(...)`.
    _sdk!.onInstallConversionData(
        (dynamic raw) => _onConversionRaw(raw));
    _sdk!.onAppOpenAttribution(
        (dynamic raw) => _appOpenPayload = _flatten(raw));
    _sdk!.onDeepLinking(_onDeepLinkRaw);

    await _sdk!.initSdk(
      registerConversionDataCallback: true,
      registerOnAppOpenAttributionCallback: true,
      registerOnDeepLinkingCallback: true,
    );
  }

  // ── callbacks ────────────────────────────────────────────────────

  void _onConversionRaw(dynamic raw) {
    unawaited(_resolveConversion(raw));
  }

  Future<void> _resolveConversion(dynamic raw) async {
    final payload = _flatten(raw);
    if (payload == null) {
      _publishConversion(<String, dynamic>{});
      return;
    }

    if (payload['af_status'] == 'Organic') {
      await Future<void>.delayed(ChaosFacade.gcdRetryDelay);
      final refreshed = await _refreshViaGcd();
      _conversionPayload = refreshed ?? payload;
    } else {
      _conversionPayload = payload;
    }
    _publishConversion(_conversionPayload!);
  }

  void _onDeepLinkRaw(DeepLinkResult result) {
    try {
      final click = result.deepLink?.clickEvent;
      if (click != null) {
        _deepLinkPayload = Map<String, dynamic>.from(click);
      }
    } catch (_) {
      // Payload stays null — treated as "no deep link".
    }
    if (!_deepLinkReady.isCompleted) _deepLinkReady.complete();
  }

  void _publishConversion(Map<String, dynamic> payload) {
    if (!_conversionReady.isCompleted) {
      _conversionReady.complete(payload);
    }
  }

  // ── waits ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> waitForConversion(Duration budget) async {
    return _conversionReady.future
        .timeout(budget, onTimeout: () => <String, dynamic>{});
  }

  Future<void> waitForDeepLink(Duration budget) async {
    await _deepLinkReady.future.timeout(budget, onTimeout: () {});
  }

  Future<String?> readUid() async {
    final sdk = _sdk;
    if (sdk == null) return null;
    try {
      return await sdk.getAppsFlyerUID();
    } catch (_) {
      return null;
    }
  }

  // ── GCD fallback ─────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _refreshViaGcd() async {
    final uid = await readUid();
    if (uid == null || uid.isEmpty) return null;
    if (ChaosFacade.appsFlyerKey.isEmpty) return null;

    final url = ChaosFacade.gcdEndpoint(
      Platform.isIOS ? ChaosFacade.iosStoreId : ChaosFacade.bundleId,
      uid,
    );
    if (url.isEmpty) return null;

    try {
      final res = await magmaHttpFleet
          .get(Uri.parse(url), headers: {
            'authorization': 'Bearer ${ChaosFacade.appsFlyerKey}',
          })
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Ignore.
    }
    return null;
  }

  // ── request body ─────────────────────────────────────────────────

  Future<Map<String, dynamic>> composeRequestBody({
    required String locale,
    String? pushToken,
  }) async {
    final body = <String, dynamic>{};

    if (_conversionPayload != null) body.addAll(_conversionPayload!);
    _deepLinkPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));
    _appOpenPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));

    body['af_id'] = (await readUid()) ?? '';
    body['bundle_id'] = ChaosFacade.bundleId;
    body['os'] = Platform.isAndroid ? 'Android' : 'iOS';
    body['store_id'] = ChaosFacade.storeId;
    body['locale'] = locale;
    if (pushToken != null && pushToken.isNotEmpty) {
      body['push_token'] = pushToken;
    }
    if (ChaosFacade.firebaseSenderId.isNotEmpty) {
      body['firebase_project_id'] = ChaosFacade.firebaseSenderId;
    }

    if (kDebugMode) {
      // ignore: avoid_print
      print('[LavaAttribution] body=${jsonEncode(body)}');
    }
    return body;
  }

  // ── helpers ──────────────────────────────────────────────────────

  Map<String, dynamic>? _flatten(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map) {
      final inner = raw['payload'];
      final source = inner is Map ? inner : raw;
      return Map<String, dynamic>.from(source);
    }
    return null;
  }
}
