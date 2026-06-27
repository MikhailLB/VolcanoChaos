import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;

import '../env/ua_fragments.dart';

// ===================================================================
// magma_http_fleet — http.Client wrapper with a real-device User-Agent
// ===================================================================
// Why a custom UA matters:
//   * The backend and several attribution networks scan UA for the
//     tell-tale "Dart/" or generic "Flutter" prefix and treat such
//     traffic as anomalous.
//   * The exact same UA must be used by both this HTTP client and the
//     WebView (`WebViewController.setUserAgent(...)`), otherwise
//     fingerprints diverge between attribution and content traffic.
//
// Identity suffix:
//   We emit a plain mobile-browser UA without any `appid/...
//   appname/...` tail. The identity suffix was previously appended,
//   but the backend / WAF was surfacing it on the user-facing page,
//   so the suffix was removed at the operator's request.
// ===================================================================

class MagmaHttpFleet extends http.BaseClient {
  final http.Client _inner = http.Client();
  String? _agent;

  String get userAgent => _agent ?? _staticFallback();

  /// Builds the UA from the live device info. Call once early in main().
  Future<void> warmUp() async {
    final probe = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) {
        _agent = await _composeAndroid(probe);
      } else if (Platform.isIOS) {
        _agent = await _composeIOS(probe);
      } else {
        _agent = _staticFallback();
      }
    } catch (_) {
      _agent = _staticFallback();
    }
  }

  Future<String> _composeAndroid(DeviceInfoPlugin probe) async {
    final info = await probe.androidInfo;
    final brand = _safe(info.brand, fallback: 'samsung');
    final model = _safe(info.model, fallback: 'SM-S931U');
    final build = _safe(
      info.display.isNotEmpty ? info.display : info.id,
      fallback: 'AP3A.240905.015.A2',
    );
    final sdk = info.version.sdkInt == 0 ? 15 : info.version.sdkInt;
    final chrome = chaosChromeFragment().isNotEmpty
        ? chaosChromeFragment()
        : '132.0.6834.163';
    final webKit = chaosWebKitFragment().isNotEmpty
        ? chaosWebKitFragment()
        : '537.36';

    return 'Mozilla/5.0 (Linux; Android $sdk; $brand $model '
        'Build/$build) AppleWebKit/$webKit (KHTML, like Gecko) '
        'Chrome/$chrome Mobile Safari/$webKit';
  }

  Future<String> _composeIOS(DeviceInfoPlugin probe) async {
    final info = await probe.iosInfo;
    final ios = info.systemVersion.replaceAll('.', '_');
    final webKit = chaosWebKitFragment().isNotEmpty
        ? chaosWebKitFragment()
        : '537.36';
    return 'Mozilla/5.0 (iPhone; CPU iPhone OS $ios like Mac OS X) '
        'AppleWebKit/$webKit (KHTML, like Gecko) '
        'Version/${info.systemVersion} Mobile/15E148 Safari/$webKit';
  }

  String _staticFallback() {
    final chrome = chaosChromeFragment().isNotEmpty
        ? chaosChromeFragment()
        : '132.0.6834.163';
    final webKit = chaosWebKitFragment().isNotEmpty
        ? chaosWebKitFragment()
        : '537.36';
    return Platform.isIOS
        ? 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
            'AppleWebKit/$webKit (KHTML, like Gecko) '
            'Version/17.5 Mobile/15E148 Safari/$webKit'
        : 'Mozilla/5.0 (Linux; Android 15; SM-S931U '
            'Build/AP3A.240905.015.A2) AppleWebKit/$webKit '
            '(KHTML, like Gecko) Chrome/$chrome Mobile Safari/$webKit';
  }

  String _safe(String value, {required String fallback}) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? fallback : trimmed;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.putIfAbsent('User-Agent', () => userAgent);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// Process-wide HTTP client. Lives until process exit.
final magmaHttpFleet = MagmaHttpFleet();
