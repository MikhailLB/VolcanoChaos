import 'package:flutter/material.dart';

// ===================================================================
// LavaOfflineStage — "no internet" screen with the volcano artwork
// ===================================================================
// The artwork itself already shows a magma "wifi-off" symbol and the
// localized message, so the screen body is just the responsive
// background + a single Retry button. No SafeArea — the artwork is
// designed edge-to-edge.
// ===================================================================

class LavaOfflineStage extends StatefulWidget {
  final WidgetBuilder onRetryRoute;

  const LavaOfflineStage({super.key, required this.onRetryRoute});

  @override
  State<LavaOfflineStage> createState() => _LavaOfflineStageState();
}

class _LavaOfflineStageState extends State<LavaOfflineStage>
    with SingleTickerProviderStateMixin {
  bool _retrying = false;
  late final AnimationController _pressCtl;

  @override
  void initState() {
    super.initState();
    _pressCtl = AnimationController(
      vsync: this,
      lowerBound: 0.92,
      upperBound: 1.0,
      duration: const Duration(milliseconds: 110),
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _pressCtl.dispose();
    super.dispose();
  }

  Future<void> _retry() async {
    if (_retrying) return;
    await _pressCtl.animateTo(_pressCtl.lowerBound);
    await _pressCtl.animateTo(_pressCtl.upperBound);
    if (!mounted) return;
    setState(() => _retrying = true);
    // A short hold keeps the spinner visible long enough to read.
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: widget.onRetryRoute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    final size = MediaQuery.of(context).size;
    final isLandscape = orientation == Orientation.landscape;

    final asset = isLandscape
        ? 'assets/portal_bg/offline_landscape.webp'
        : 'assets/portal_bg/offline_portrait.webp';

    // Button anchored relative to the dialog plate inside the artwork.
    // The plate sits roughly at 55% of the height in portrait and 50%
    // in landscape, so the button hovers just below it.
    final buttonTop = isLandscape ? size.height * 0.68 : size.height * 0.70;
    final buttonWidth = isLandscape ? size.width * 0.30 : size.width * 0.65;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0500),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(asset, fit: BoxFit.cover),
          Positioned(
            top: buttonTop,
            left: (size.width - buttonWidth) / 2,
            width: buttonWidth,
            child: ScaleTransition(
              scale: _pressCtl,
              child: _ChaosRetryButton(
                busy: _retrying,
                onTap: _retry,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChaosRetryButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onTap;

  const _ChaosRetryButton({required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          gradient: busy
              ? null
              : const LinearGradient(
                  colors: [Color(0xFFFFB300), Color(0xFFFF6A00)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
          color: busy ? const Color(0xFF3A1500) : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFFB300), width: 2),
          boxShadow: busy
              ? const []
              : const [
                  BoxShadow(
                    color: Color(0xCCFF6A00),
                    blurRadius: 24,
                    spreadRadius: 1,
                    offset: Offset(0, 6),
                  ),
                ],
        ),
        child: Center(
          child: busy
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Color(0xFFFFE082)),
                      ),
                    ),
                    SizedBox(width: 14),
                    Text(
                      'Reconnecting…',
                      style: TextStyle(
                        color: Color(0xFFFFE082),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                )
              : const Text(
                  'TRY AGAIN',
                  style: TextStyle(
                    color: Color(0xFF1B0700),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
        ),
      ),
    );
  }
}
