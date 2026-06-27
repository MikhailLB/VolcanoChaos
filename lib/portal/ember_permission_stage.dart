import 'package:flutter/material.dart';

import '../core/chaos_vault.dart';
import '../core/ember_push_pipeline.dart';
import '../core/lava_net_probe.dart';
import '../env/chaos_facade.dart';
import 'portal_stage.dart' deferred as portal;

// ===================================================================
// EmberPermissionStage — "Allow notifications" promo screen
// ===================================================================
// The artwork already contains the heading, sub-line and a bell icon,
// so the screen is just background + two button widgets at the
// bottom: Accept (primary) and Skip (subdued link).
//
// Per spec:
//   • Accept asks the OS for permission. If the OS denies, we stamp
//     a 3-day cooldown so we won't pester the user immediately. The
//     OS-denied lock (so we never show the screen again at all) is
//     handled by EmberPushPipeline.requestPermission().
//   • Skip stamps the same 3-day cooldown without asking.
//   • Either way the user is forwarded to the portal stage.
// ===================================================================

class EmberPermissionStage extends StatefulWidget {
  final ChaosVault vault;
  final EmberPushPipeline pipeline;
  final LavaNetProbe netProbe;
  final String portalUrl;

  const EmberPermissionStage({
    super.key,
    required this.vault,
    required this.pipeline,
    required this.netProbe,
    required this.portalUrl,
  });

  @override
  State<EmberPermissionStage> createState() => _EmberPermissionStageState();
}

class _EmberPermissionStageState extends State<EmberPermissionStage> {
  bool _busy = false;

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    final granted = await widget.pipeline.requestPermission();
    if (!granted) {
      await _scheduleCooldown();
    }
    if (!mounted) return;
    await _forward();
  }

  Future<void> _skip() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _scheduleCooldown();
    if (!mounted) return;
    await _forward();
  }

  Future<void> _scheduleCooldown() {
    final next = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        ChaosFacade.notificationSkipCooldownSeconds;
    return widget.vault.scheduleNotifCooldown(next);
  }

  Future<void> _forward() async {
    await portal.loadLibrary();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => portal.PortalStage(
          initialUrl: widget.portalUrl,
          vault: widget.vault,
          pipeline: widget.pipeline,
          netProbe: widget.netProbe,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    final size = MediaQuery.of(context).size;
    final isLandscape = orientation == Orientation.landscape;

    final asset = isLandscape
        ? 'assets/portal_bg/notif_promo_landscape.webp'
        : 'assets/portal_bg/notif_promo_portrait.webp';

    return Scaffold(
      backgroundColor: const Color(0xFF0B0500),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover),

          // Portrait: Accept + Skip vertically near the bottom.
          // Landscape: both controls in a single horizontal row.
          if (isLandscape)
            Positioned(
              left: 0,
              right: 0,
              bottom: size.height * 0.07,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: size.width * 0.28,
                    child: _AcceptPad(
                      busy: _busy,
                      onTap: _accept,
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 24),
                  SizedBox(
                    width: size.width * 0.28,
                    child: _SkipPad(
                      busy: _busy,
                      onTap: _skip,
                      compact: true,
                    ),
                  ),
                ],
              ),
            )
          else
            Positioned(
              left: size.width * 0.08,
              right: size.width * 0.08,
              bottom: size.height * 0.07,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _AcceptPad(busy: _busy, onTap: _accept),
                  const SizedBox(height: 14),
                  _SkipPad(busy: _busy, onTap: _skip),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AcceptPad extends StatefulWidget {
  final bool busy;
  final VoidCallback onTap;
  final bool compact;
  const _AcceptPad({
    required this.busy,
    required this.onTap,
    this.compact = false,
  });

  @override
  State<_AcceptPad> createState() => _AcceptPadState();
}

class _AcceptPadState extends State<_AcceptPad>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine;
  late final Animation<double> _glow;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _shine = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _glow = CurvedAnimation(parent: _shine, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedBuilder(
        animation: _glow,
        builder: (_, _) {
          final v = _glow.value;
          return AnimatedScale(
            scale: _pressed ? 0.965 : 1.0,
            duration: const Duration(milliseconds: 90),
            child: Container(
              width: double.infinity,
              height: widget.compact ? 44 : 58,
              decoration: BoxDecoration(
                gradient: _pressed
                    ? const LinearGradient(
                        colors: [Color(0xFFCB7300), Color(0xFF9F4F00)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : const LinearGradient(
                        colors: [Color(0xFFFFC107), Color(0xFFFF6A00)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFFFE082),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF6A00).withValues(
                      alpha: widget.busy ? 0.25 : 0.4 + 0.45 * v,
                    ),
                    blurRadius: widget.busy ? 12 : 18 + 14 * v,
                    spreadRadius: widget.busy ? 0 : 2 + 3 * v,
                    offset: const Offset(0, 6),
                  ),
                  const BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  'Accept',
                  style: TextStyle(
                    color: const Color(0xFF1B0700),
                    fontSize: widget.compact ? 17 : 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SkipPad extends StatefulWidget {
  final bool busy;
  final VoidCallback onTap;
  final bool compact;
  const _SkipPad({
    required this.busy,
    required this.onTap,
    this.compact = false,
  });

  @override
  State<_SkipPad> createState() => _SkipPadState();
}

class _SkipPadState extends State<_SkipPad> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.965 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Container(
          width: double.infinity,
          height: widget.compact ? 44 : 58,
          decoration: BoxDecoration(
            // Same gradient as Accept — Skip now reads as a peer button
            // rather than a subdued text link.
            gradient: _pressed
                ? const LinearGradient(
                    colors: [Color(0xFFCB7300), Color(0xFF9F4F00)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : const LinearGradient(
                    colors: [Color(0xFFFFC107), Color(0xFFFF6A00)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFFFFE082),
              width: 1.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Text(
              'Skip',
              style: TextStyle(
                color: const Color(0xFF1B0700),
                fontSize: widget.compact ? 17 : 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
