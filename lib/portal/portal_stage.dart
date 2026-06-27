import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/chaos_vault.dart';
import '../core/ember_push_pipeline.dart';
import '../core/lava_net_probe.dart';
import '../core/magma_http_fleet.dart';
import 'lava_offline_stage.dart';

// ===================================================================
// PortalStage — Full-bleed WebView shell (the "portal mode" UI)
// ===================================================================
//
// Why deferred-imported:
//   The WebView engine is heavy. Splash imports this file via
//   `deferred as portal` and only calls `loadLibrary()` once the
//   server confirms the user qualifies for portal mode. Native-game
//   users never pay that cost.
//
// Pitfalls addressed:
//   §3 — `_offlineDebounce` swallows the ~700 ms VPN flicker before
//        we navigate to the offline stage.
//   §4 — `onWebResourceError` raises `_spinning` IMMEDIATELY so the
//        Android-robot native error page never peeks through, and
//        DNS-style codes skip the redundant probe.
//   `adjustResize` + `resizeToAvoidBottomInset: false` (item §10).
// ===================================================================

/// Hook so other screens can pre-warm the engine if they want to.
/// Currently a no-op, but kept as the documented entry point.
Future<void> warmPortalEngine() async {}

class PortalStage extends StatefulWidget {
  final String initialUrl;
  final ChaosVault vault;
  final EmberPushPipeline pipeline;
  final LavaNetProbe netProbe;

  const PortalStage({
    super.key,
    required this.initialUrl,
    required this.vault,
    required this.pipeline,
    required this.netProbe,
  });

  @override
  State<PortalStage> createState() => _PortalStageState();
}

class _PortalStageState extends State<PortalStage>
    with WidgetsBindingObserver {
  late final WebViewController _web;
  bool _spinning = true;
  bool _routedToOffline = false;

  String? _lastMainFrameUrl;
  int _redirectRetries = 0;

  StreamSubscription<List<ConnectivityResult>>? _netSub;
  Timer? _offlineDebounce;

  void _applySystemChrome() {
    // Show the system bars (status + navigation) instead of hiding them,
    // so the WebView lives strictly inside the Safe Area. The bars get a
    // translucent treatment so the brand artwork still shows through.
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _applySystemChrome();

    _web = _buildController();
    _web.loadRequest(Uri.parse(widget.initialUrl));

    widget.pipeline.onPortalUrl = (url) {
      if (!mounted) return;
      _web.loadRequest(Uri.parse(url));
    };

    _netSub = widget.netProbe.changes.listen((channels) {
      final allDown =
          channels.every((c) => c == ConnectivityResult.none);
      if (!allDown) {
        _offlineDebounce?.cancel();
        return;
      }
      _offlineDebounce?.cancel();
      _offlineDebounce = Timer(
        const Duration(milliseconds: 700),
        _routeOffline,
      );
    });
  }

  WebViewController _buildController() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(magmaHttpFleet.userAgent)
      ..setBackgroundColor(Colors.black)
      ..enableZoom(false)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (!mounted) return;
          setState(() => _spinning = true);
        },
        onPageFinished: (_) {
          if (!mounted) return;
          setState(() => _spinning = false);
          _redirectRetries = 0;
          _patchSafeAreaCss();
          _patchKeyboardScroll();
        },
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri == null) return NavigationDecision.prevent;
          final scheme = uri.scheme;
          if (scheme == 'http' ||
              scheme == 'https' ||
              scheme == 'about' ||
              scheme == 'data' ||
              scheme == 'blob') {
            if (request.isMainFrame) {
              _lastMainFrameUrl = request.url;
            }
            return NavigationDecision.navigate;
          }
          _openExternal(uri);
          return NavigationDecision.prevent;
        },
        onWebResourceError: _onWebError,
        onHttpError: (_) {},
      ));

    if (Platform.isAndroid) {
      _configureAndroid(controller);
    }
    return controller;
  }

  void _configureAndroid(WebViewController controller) {
    final platform = controller.platform;
    if (platform is! AndroidWebViewController) return;

    platform.setMediaPlaybackRequiresUserGesture(false);
    platform.setOnShowFileSelector(_pickFiles);

    final cookies = AndroidWebViewCookieManager(
      AndroidWebViewCookieManagerCreationParams
          .fromPlatformWebViewCookieManagerCreationParams(
        const PlatformWebViewCookieManagerCreationParams(),
      ),
    );
    cookies.setAcceptThirdPartyCookies(platform, true);
  }

  Future<List<String>> _pickFiles(FileSelectorParams params) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: params.mode == FileSelectorMode.openMultiple,
        type: FileType.any,
      );
      if (result == null) return const [];
      return result.files
          .where((f) => f.path != null && f.path!.isNotEmpty)
          .map((f) => Uri.file(f.path!).toString())
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _onWebError(WebResourceError error) {
    if (error.isForMainFrame != true) return;

    final blurb = error.description.toLowerCase();

    // Affiliate chains sometimes overshoot — give them three tries.
    final tooManyRedirects = blurb.contains('too_many_redirects') ||
        blurb.contains('too many redirects') ||
        error.errorCode == -1007 ||
        error.errorCode == -9;
    if (tooManyRedirects &&
        _lastMainFrameUrl != null &&
        _redirectRetries < 3) {
      _redirectRetries++;
      _web.loadRequest(Uri.parse(_lastMainFrameUrl!));
      return;
    }

    // Cover the native error page before anyone sees the robot icon.
    if (mounted) setState(() => _spinning = true);

    final dnsOrDrop = blurb.contains('name_not_resolved') ||
        blurb.contains('err_name_not_resolved') ||
        blurb.contains('internet_disconnected') ||
        blurb.contains('network_changed') ||
        error.errorCode == -105 ||
        error.errorCode == -106 ||
        error.errorCode == -21;

    if (dnsOrDrop) {
      _routeOffline();
    } else {
      _routeOfflineIfDown();
    }
  }

  Future<void> _routeOfflineIfDown() async {
    if (_routedToOffline) return;
    final online = await widget.netProbe.isReachable();
    if (online || !mounted) return;
    _routeOffline();
  }

  Future<void> _routeOffline() async {
    if (_routedToOffline || !mounted) return;
    _routedToOffline = true;
    final currentUrl = await _web.currentUrl() ?? widget.initialUrl;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LavaOfflineStage(
          onRetryRoute: (_) => PortalStage(
            initialUrl: currentUrl,
            vault: widget.vault,
            pipeline: widget.pipeline,
            netProbe: widget.netProbe,
          ),
        ),
      ),
    );
  }

  /// CSS override that flattens `safe-area-inset-*` and patches the
  /// viewport meta. Re-applies on SPA route changes and lazy-loaded
  /// sites; pauses while the keyboard is visible to avoid pitfall §3B.
  void _patchSafeAreaCss() {
    _web.runJavaScript(r'''
(function() {
  if (window.__vcSafeAreaWired) return;
  window.__vcSafeAreaWired = true;
  var TAG = '__vcSafeArea';
  var CSS =
    ':root{' +
      '--safe-area-inset-top:0px!important;' +
      '--safe-area-inset-right:0px!important;' +
      '--safe-area-inset-bottom:0px!important;' +
      '--safe-area-inset-left:0px!important;' +
      '--sat:0px!important;--sar:0px!important;' +
      '--sab:0px!important;--sal:0px!important;' +
      '--safe-top:0px!important;--safe-right:0px!important;' +
      '--safe-bottom:0px!important;--safe-left:0px!important;' +
    '}' +
    'html,body,#__nuxt,#__layout,#app,#root,' +
    '.gameview-mobile-header{' +
      'padding-top:0!important;' +
      'padding-left:0!important;' +
      'padding-right:0!important;' +
      'margin-top:0!important;' +
    '}';
  function kbOpen() {
    if (!window.visualViewport) return false;
    return window.visualViewport.height < window.innerHeight * 0.75;
  }
  function paint() {
    if (kbOpen()) return;
    var head = document.head || document.documentElement;
    if (!head) return;
    var meta = document.querySelector('meta[name="viewport"]');
    if (meta && !/viewport-fit\s*=\s*contain/i.test(meta.getAttribute('content') || '')) {
      var prev = (meta.getAttribute('content') || '')
        .replace(/,?\s*viewport-fit\s*=\s*\w+/ig, '').trim();
      meta.setAttribute(
        'content',
        prev + (prev ? ', ' : '') + 'viewport-fit=contain'
      );
    }
    var sheet = document.getElementById(TAG);
    if (!sheet) {
      sheet = document.createElement('style');
      sheet.id = TAG;
      head.appendChild(sheet);
    }
    if (sheet.textContent !== CSS) sheet.textContent = CSS;
    if (head.lastElementChild !== sheet) head.appendChild(sheet);
  }
  paint();
  ['pushState', 'replaceState'].forEach(function(fn) {
    var orig = history[fn];
    history[fn] = function() {
      var r = orig.apply(this, arguments);
      setTimeout(paint, 80);
      setTimeout(paint, 400);
      return r;
    };
  });
  window.addEventListener('popstate', function() { setTimeout(paint, 80); });
  setInterval(paint, 2500);
})();
''');
  }

  /// Scrolls focused inputs above the keyboard. `behavior:'auto'` is
  /// intentional — `'smooth'` collides with the keyboard animation and
  /// causes the visible "jitter" described in pitfall §3.
  void _patchKeyboardScroll() {
    _web.runJavaScript(r'''
(function() {
  if (window.__vcKbScrollWired) return;
  window.__vcKbScrollWired = true;
  function isInput(el) {
    return el && (el.tagName === 'INPUT'
                || el.tagName === 'TEXTAREA'
                || el.isContentEditable);
  }
  function ride() {
    var el = document.activeElement;
    if (!isInput(el)) return;
    var vp = window.visualViewport;
    if (vp) {
      var box = el.getBoundingClientRect();
      var bottom = vp.offsetTop + vp.height;
      if (box.bottom > bottom - 20 || box.top < vp.offsetTop) {
        el.scrollIntoView({ behavior: 'auto', block: 'nearest' });
      }
    } else {
      el.scrollIntoView({ behavior: 'auto', block: 'nearest' });
    }
  }
  document.addEventListener('focusin', function(e) {
    if (isInput(e.target)) setTimeout(ride, 350);
  });
  if (window.visualViewport) {
    var prev = window.visualViewport.height;
    window.visualViewport.addEventListener('resize', function() {
      var h = window.visualViewport.height;
      if (h < prev) setTimeout(ride, 120);
      prev = h;
    });
  }
})();
''');
  }

  Future<void> _openExternal(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Nothing to launch — drop silently.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _applySystemChrome();
  }

  @override
  void dispose() {
    _offlineDebounce?.cancel();
    _netSub?.cancel();
    widget.pipeline.onPortalUrl = null;
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> _onBack() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // CRITICAL: keep false. We pair Manifest's adjustResize with
        // Flutter NOT also resizing — otherwise the WebView gets two
        // resize signals and the keyboard jumps (pitfall §10).
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          // WebView lives strictly inside the system Safe Area so the
          // status bar, navigation bar and any display cutouts never
          // overlap rendered web content.
          top: true,
          bottom: true,
          left: true,
          right: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              WebViewWidget(controller: _web),
              if (_spinning)
                Container(
                  color: const Color(0xCC000000),
                  child: const Center(
                    child: CircularProgressIndicator(
                      valueColor:
                          AlwaysStoppedAnimation<Color>(Color(0xFFFF6A00)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
