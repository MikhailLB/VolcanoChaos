import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/mineral.dart';
import '../utils/constants.dart';
import 'menu_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressCtrl;

  @override
  void initState() {
    super.initState();
    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final stopwatch = Stopwatch()..start();
    // ignore: use_build_context_synchronously
    await precacheImage(const AssetImage(AssetPaths.bg), context);
    if (!mounted) return;
    // ignore: use_build_context_synchronously
    await precacheImage(const AssetImage(AssetPaths.volcano), context);
    if (!mounted) return;
    // ignore: use_build_context_synchronously
    await precacheImage(const AssetImage(AssetPaths.tube), context);
    if (!mounted) return;
    // ignore: use_build_context_synchronously
    await precacheImage(const AssetImage(AssetPaths.gameName), context);
    for (final t in Minerals.all) {
      if (!mounted) return;
      // ignore: use_build_context_synchronously
      await precacheImage(AssetImage(Minerals.of(t).asset), context);
    }
    final elapsed = stopwatch.elapsedMilliseconds;
    if (elapsed < 1800) {
      await Future.delayed(Duration(milliseconds: 1800 - elapsed));
    }
    if (!mounted) return;
    // Фиксируем только портрет перед переходом в игру.
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MenuScreen()),
    );
  }

  @override
  void dispose() {
    _progressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final bgAsset =
        isLandscape ? AssetPaths.loadingHorizontal : AssetPaths.loadingVertical;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(bgAsset, fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.15)),
          Padding(
            padding: const EdgeInsets.only(bottom: 60, left: 40, right: 40),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'LOADING...',
                    style: TextStyle(
                      color: GameColors.textLight,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      letterSpacing: 3,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 6),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 18,
                      child: Stack(
                        children: [
                          Container(color: Colors.black.withValues(alpha: 0.6)),
                          AnimatedBuilder(
                            animation: _progressCtrl,
                            builder: (context, _) {
                              return FractionallySizedBox(
                                widthFactor: _progressCtrl.value,
                                child: Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        GameColors.glow,
                                        GameColors.lavaOrange,
                                        GameColors.lavaRed,
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.black, width: 2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
