import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chaos_config_gateway.dart';
import '../core/chaos_vault.dart';
import '../core/ember_push_pipeline.dart';
import '../core/lava_attribution_engine.dart';
import '../core/lava_net_probe.dart';
import '../dto/chaos_route_mode.dart';
import '../env/chaos_facade.dart';
import '../models/mineral.dart';
import '../screens/menu_screen.dart';
import '../utils/constants.dart';
import 'ember_permission_stage.dart';
import 'lava_offline_stage.dart';
import 'portal_stage.dart' deferred as portal;

// ===================================================================
// EruptionSplashStage — Routing brain + loading visuals
// ===================================================================
// Flow:
//   1. Decide which mode the user is in by reading ChaosVault.
//   2. If `native`, preload game assets and forward to MenuScreen.
//      We don't hit the network again — the verdict is locked.
//   3. If `portal`, prefer a cold-tap push URL; otherwise ask the
//      backend with a tight attribution budget, fall back to saved
//      URL on failure, fall back to the offline stage on no-net.
//   4. If `fresh`, run the full first-launch dance with the bigger
//      attribution budget, persist whichever mode the server picks.
//
// The loading visuals reuse the project's existing splash assets
// (Vertical/Horizontal_LoadingScreen.webp + the lava-coloured
// progress bar). That keeps the native game's reviewer-visible
// experience untouched.
// ===================================================================

class EruptionSplashStage extends StatefulWidget {
  final ChaosVault vault;
  final LavaNetProbe netProbe;
  final LavaAttributionEngine attribution;
  final ChaosConfigGateway gateway;
  final EmberPushPipeline pipeline;

  const EruptionSplashStage({
    super.key,
    required this.vault,
    required this.netProbe,
    required this.attribution,
    required this.gateway,
    required this.pipeline,
  });

  @override
  State<EruptionSplashStage> createState() => _EruptionSplashStageState();
}

class _EruptionSplashStageState extends State<EruptionSplashStage>
    with TickerProviderStateMixin {
  /// Drives the horizontal fill. Animates between discrete checkpoints
  /// of the boot sequence; only reaches 1.0 right before navigation.
  late final AnimationController _progressCtl;

  /// Drives the trailing dots in the "Loading" label.
  late final AnimationController _dotsCtl;

  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _progressCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
      value: 0.0,
    );
    _dotsCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) => _route());
  }

  @override
  void dispose() {
    widget.pipeline.onTokenRotation = null;
    _progressCtl.dispose();
    _dotsCtl.dispose();
    super.dispose();
  }

  /// Animates the bar to [target] (0.0 .. 1.0) over [duration].
  Future<void> _advanceProgress(double target,
      {Duration? duration}) async {
    if (!mounted) return;
    await _progressCtl.animateTo(
      target,
      duration: duration ?? const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  // ── Entry point: chooses one of three flows. ────────────────────

  Future<void> _route() async {
    widget.pipeline.onTokenRotation = _onTokenRotation;
    await _advanceProgress(0.08, duration: const Duration(milliseconds: 250));
    await widget.pipeline.ignite();
    await _advanceProgress(0.18);

    switch (widget.vault.readRouteMode()) {
      case ChaosRouteMode.native:
        await _bootNativeFlow();
        return;
      case ChaosRouteMode.portal:
        await _bootWarmPortalFlow();
        return;
      case ChaosRouteMode.fresh:
        await _bootFreshFlow();
        return;
    }
  }

  // ── Fresh install. Determines the mode and locks it in. ─────────

  Future<void> _bootFreshFlow() async {
    final reachable = await widget.netProbe.isReachable();
    if (!reachable) {
      _routeOffline();
      return;
    }
    await _advanceProgress(0.30);

    await widget.attribution.boot();
    await Future.wait([
      widget.attribution.waitForConversion(ChaosFacade.coldAttributionBudget),
      widget.attribution.waitForDeepLink(ChaosFacade.deepLinkBudget),
    ]);
    await _advanceProgress(0.62, duration: const Duration(milliseconds: 500));

    final body = await widget.attribution.composeRequestBody(
      locale: Platform.localeName.replaceAll('-', '_'),
      pushToken: widget.pipeline.token,
    );
    final verdict = await widget.gateway.ask(body);
    await _advanceProgress(0.82);

    if (verdict.hasUrl) {
      await widget.vault.writeRouteMode(ChaosRouteMode.portal);
      await _completeProgressAndForwardToPortal(verdict.portalUrl!);
    } else {
      await widget.vault.writeRouteMode(ChaosRouteMode.native);
      await _completeProgressAndForwardToNative();
    }
  }

  // ── Returning portal user. Push URL has priority. ───────────────

  Future<void> _bootWarmPortalFlow() async {
    final reachable = await widget.netProbe.isReachable();
    if (!reachable) {
      _routeOffline();
      return;
    }
    await _advanceProgress(0.32);

    final boot = await widget.vault.consumeBootPortalUrl();
    if (boot != null) {
      await _completeProgressAndForwardToPortal(boot);
      return;
    }

    final savedUrl = await widget.vault.readPortalUrl();

    await widget.attribution.boot();
    await Future.wait([
      widget.attribution.waitForConversion(ChaosFacade.warmAttributionBudget),
      widget.attribution.waitForDeepLink(ChaosFacade.deepLinkBudget),
    ]);
    await _advanceProgress(0.66, duration: const Duration(milliseconds: 500));

    final body = await widget.attribution.composeRequestBody(
      locale: Platform.localeName.replaceAll('-', '_'),
      pushToken: widget.pipeline.token,
    );
    final verdict = await widget.gateway.ask(body);
    await _advanceProgress(0.84);

    if (verdict.hasUrl) {
      await _completeProgressAndForwardToPortal(verdict.portalUrl!);
      return;
    }

    if (savedUrl != null && savedUrl.isNotEmpty) {
      await _completeProgressAndForwardToPortal(savedUrl);
      return;
    }

    _routeOffline();
  }

  // ── Native (white) mode — no network calls at all. ──────────────

  Future<void> _bootNativeFlow() async {
    await _advanceProgress(0.35);
    await _precacheNativeAssets();
    await _advanceProgress(0.82);
    // Native (organic) users never reach the styled permission promo,
    // so ask the OS for POST_NOTIFICATIONS here. The first call shows
    // the system dialog; subsequent calls are no-ops because the vault
    // remembers the grant / OS-denied state.
    await widget.pipeline.requestPermissionSilently();
    await _completeProgress();
    if (!mounted) return;
    _goNative();
  }

  // ── Final navigators (each runs at most once). ──────────────────

  Future<void> _completeProgressAndForwardToPortal(String url) async {
    await _completeProgress();
    if (!mounted) return;
    await _goPortal(url);
  }

  Future<void> _completeProgressAndForwardToNative() async {
    await _precacheNativeAssets();
    await _completeProgress();
    if (!mounted) return;
    _goNative();
  }

  /// Snap the bar to full ONLY at the very last moment before navigation.
  Future<void> _completeProgress() async {
    if (!mounted) return;
    await _progressCtl.animateTo(
      1.0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
    await Future<void>.delayed(const Duration(milliseconds: 220));
  }

  Future<void> _goPortal(String url) async {
    if (_navigated) return;
    _navigated = true;

    await portal.loadLibrary();
    await portal.warmPortalEngine();
    if (!mounted) return;

    if (widget.vault.shouldOfferNotifPrompt()) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => EmberPermissionStage(
            vault: widget.vault,
            pipeline: widget.pipeline,
            netProbe: widget.netProbe,
            portalUrl: url,
          ),
        ),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => portal.PortalStage(
            initialUrl: url,
            vault: widget.vault,
            pipeline: widget.pipeline,
            netProbe: widget.netProbe,
          ),
        ),
      );
    }
  }

  void _goNative() {
    if (_navigated) return;
    _navigated = true;

    // Re-lock portrait before handing control to the existing menu.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MenuScreen()),
    );
  }

  void _routeOffline() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LavaOfflineStage(
          onRetryRoute: (_) => EruptionSplashStage(
            vault: widget.vault,
            netProbe: widget.netProbe,
            attribution: widget.attribution,
            gateway: widget.gateway,
            pipeline: widget.pipeline,
          ),
        ),
      ),
    );
  }

  // ── Token refresh re-POSTs the config endpoint with the new token,
  //    so the backend doesn't get stuck with a dead FCM token. ──────

  Future<void> _onTokenRotation(String token) async {
    try {
      final body = await widget.attribution.composeRequestBody(
        locale: Platform.localeName.replaceAll('-', '_'),
        pushToken: token,
      );
      await widget.gateway.ask(body);
    } catch (_) {
      // The next launch will retry; nothing else to do.
    }
  }

  Future<void> _precacheNativeAssets() async {
    const paths = <String>[
      AssetPaths.bg,
      AssetPaths.volcano,
      AssetPaths.tube,
      AssetPaths.gameName,
    ];
    for (final p in paths) {
      if (!mounted) return;
      await precacheImage(AssetImage(p), context);
    }
    for (final mineral in Minerals.all) {
      if (!mounted) return;
      await precacheImage(AssetImage(Minerals.of(mineral).asset), context);
    }
  }

  // ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final asset = landscape
        ? AssetPaths.loadingHorizontal
        : AssetPaths.loadingVertical;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.20)),
          Padding(
            padding: EdgeInsets.only(
              bottom: landscape ? 36 : 64,
              left: landscape ? 80 : 40,
              right: landscape ? 80 : 40,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LoadingDotsLabel(controller: _dotsCtl),
                  const SizedBox(height: 14),
                  _LavaProgressBar(animation: _progressCtl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal left-to-right progress bar. The fill width tracks the
/// driving `Animation<double>` exactly — splash code is responsible
/// for nudging it forward through the boot sequence and only snapping
/// it to 1.0 right before navigation.
class _LavaProgressBar extends StatelessWidget {
  final Animation<double> animation;
  const _LavaProgressBar({required this.animation});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 16,
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: animation.value.clamp(0.0, 1.0),
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            GameColors.glow,
                            GameColors.lavaOrange,
                            GameColors.lavaRed,
                          ],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: GameColors.lavaOrange
                                .withValues(alpha: 0.55),
                            blurRadius: 12,
                            offset: const Offset(0, 0),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            // Outline.
            Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.7),
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Loading" plus 0..3 animated trailing dots. Width is reserved for
/// all three dots so the label doesn't jitter as they appear.
class _LoadingDotsLabel extends StatelessWidget {
  final AnimationController controller;
  const _LoadingDotsLabel({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final step = ((controller.value * 4).floor()) % 4; // 0..3
        final dots = '.' * step;
        return Stack(
          alignment: Alignment.center,
          children: [
            // Phantom widest variant reserves horizontal space so
            // the visible label is always horizontally centred.
            const Opacity(
              opacity: 0,
              child: Text(
                'Loading...',
                style: _labelStyle,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Loading$dots',
                style: _labelStyle,
              ),
            ),
          ],
        );
      },
    );
  }
}

const TextStyle _labelStyle = TextStyle(
  color: GameColors.textLight,
  fontWeight: FontWeight.w800,
  fontSize: 18,
  letterSpacing: 1.6,
  shadows: [
    Shadow(color: Colors.black, blurRadius: 6),
  ],
);
