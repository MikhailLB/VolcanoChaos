import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/mineral.dart';
import '../utils/constants.dart';
import 'mineral_sprite.dart';

class SortTube extends StatelessWidget {
  final MineralType type;
  final int count;
  final bool highlight;
  final bool flash;
  final VoidCallback onTap;
  final double width;

  const SortTube({
    super.key,
    required this.type,
    required this.count,
    required this.onTap,
    this.highlight = false,
    this.flash = false,
    this.width = 64,
  });

  @override
  Widget build(BuildContext context) {
    final glowColor = flash
        ? GameColors.glow
        : (highlight ? GameColors.lavaRed : Colors.transparent);

    final tubeHeight = width * 1.7;
    final iconSize = width * 0.78;
    final totalHeight = iconSize + 6 + tubeHeight;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: width,
        height: totalHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: (width - iconSize) / 2,
              child: Container(
                width: iconSize,
                height: iconSize,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.55),
                  border: Border.all(
                    color: glowColor != Colors.transparent
                        ? glowColor
                        : GameColors.lavaOrange.withValues(alpha: 0.9),
                    width: 2,
                  ),
                  boxShadow: [
                    if (glowColor != Colors.transparent)
                      BoxShadow(
                        color: glowColor.withValues(alpha: 0.7),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                  ],
                ),
                child: MineralSprite(type: type, size: iconSize - 8),
              ),
            ),
            Positioned(
              top: iconSize + 6,
              left: 0,
              width: width,
              height: tubeHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(AssetPaths.tube, fit: BoxFit.contain),
                  ),
                  Positioned(
                    left: width * 0.24,
                    right: width * 0.24,
                    top: tubeHeight * 0.14,
                    bottom: tubeHeight * 0.17,
                    child: _TubeContents(type: type, count: count),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TubeContents extends StatelessWidget {
  final MineralType type;
  final int count;

  static const int maxVisible = 4;

  const _TubeContents({required this.type, required this.count});

  @override
  Widget build(BuildContext context) {
    final shown = count.clamp(0, maxVisible);
    if (shown == 0) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // Размер минерала подбираем так, чтобы maxVisible штук гарантированно
        // помещались по высоте и не вылезали за стекло.
        final mineralSize = math.min(w, h / maxVisible);
        return ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < shown; i++)
                  MineralSprite(type: type, size: mineralSize),
              ],
            ),
          ),
        );
      },
    );
  }
}
