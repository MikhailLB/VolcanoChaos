import 'package:flutter/material.dart';

import '../models/level.dart';
import '../services/progress_service.dart';
import '../utils/constants.dart';
import 'game_screen.dart';

class LevelSelectScreen extends StatelessWidget {
  const LevelSelectScreen({super.key});

  static const int _totalLevels = 30;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(AssetPaths.bg, fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.55)),
          SafeArea(
            child: Column(
              children: [
                _Header(),
                const SizedBox(height: 8),
                Expanded(child: _LevelGrid()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Material(
            color: Colors.black.withValues(alpha: 0.55),
            shape: const CircleBorder(
              side: BorderSide(color: GameColors.lavaOrange, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).pop(),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(Icons.arrow_back_rounded,
                    color: GameColors.textLight, size: 22),
              ),
            ),
          ),
          const SizedBox(width: 16),
          const Text(
            'SELECT LEVEL',
            style: TextStyle(
              color: GameColors.textLight,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              shadows: [Shadow(color: Colors.black, blurRadius: 6)],
            ),
          ),
          const Spacer(),
          ValueListenableBuilder<int>(
            valueListenable: ProgressService.instance.bestScore,
            builder: (context2, best, child) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GameColors.glow, width: 2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_rounded,
                      color: GameColors.glow, size: 18),
                  const SizedBox(width: 6),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BEST',
                        style: TextStyle(
                          color: GameColors.glow,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          height: 1,
                        ),
                      ),
                      Text(
                        best.toString(),
                        style: const TextStyle(
                          color: GameColors.textLight,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                    ],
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

class _LevelGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ProgressService.instance.maxUnlocked,
      builder: (context, maxUnlocked, child) {
        return GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.85,
          ),
          itemCount: LevelSelectScreen._totalLevels,
          itemBuilder: (context, index) {
            final levelNum = index + 1;
            final unlocked = levelNum <= maxUnlocked;
            return _LevelCard(
              number: levelNum,
              unlocked: unlocked,
              onTap: unlocked
                  ? () => _startLevel(context, levelNum)
                  : null,
            );
          },
        );
      },
    );
  }

  void _startLevel(BuildContext context, int number) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(startLevel: number),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  final int number;
  final bool unlocked;
  final VoidCallback? onTap;

  const _LevelCard({
    required this.number,
    required this.unlocked,
    this.onTap,
  });

  Color get _difficultyColor {
    if (number <= 5) return const Color(0xFF66BB6A);
    if (number <= 10) return const Color(0xFFFFCA28);
    if (number <= 20) return const Color(0xFFFF7043);
    return const Color(0xFFEF5350);
  }

  String get _difficultyLabel {
    if (number <= 5) return 'EASY';
    if (number <= 10) return 'MED';
    if (number <= 20) return 'HARD';
    return 'MAX';
  }

  @override
  Widget build(BuildContext context) {
    final level = GameLevel.forNumber(number);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: unlocked
              ? Colors.black.withValues(alpha: 0.65)
              : Colors.black.withValues(alpha: 0.4),
          border: Border.all(
            color: unlocked
                ? _difficultyColor.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.15),
            width: 2,
          ),
          boxShadow: unlocked
              ? [
                  BoxShadow(
                    color: _difficultyColor.withValues(alpha: 0.3),
                    blurRadius: 10,
                    spreadRadius: 0,
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (unlocked) ...[
              Text(
                '$number',
                style: TextStyle(
                  color: _difficultyColor,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _difficultyColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: _difficultyColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  _difficultyLabel,
                  style: TextStyle(
                    color: _difficultyColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '⊙ ${level.target}',
                style: const TextStyle(
                  color: GameColors.textLight,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else ...[
              Icon(
                Icons.lock_rounded,
                color: Colors.white.withValues(alpha: 0.25),
                size: 28,
              ),
              const SizedBox(height: 4),
              Text(
                '$number',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.2),
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
