import 'package:flutter/material.dart';
import '../utils/constants.dart';

class LavaButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;
  final double width;
  final double height;
  final bool small;

  const LavaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.width = 240,
    this.height = 64,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: GameColors.lavaOrange.withValues(alpha: 0.45),
              blurRadius: 14,
              spreadRadius: 0,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  GameColors.lavaOrange,
                  GameColors.lavaRed,
                  GameColors.lavaDeep,
                ],
              ),
              border: Border.all(color: Colors.black, width: 2),
            ),
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              splashColor: Colors.white.withValues(alpha: 0.2),
              highlightColor: Colors.black.withValues(alpha: 0.1),
              child: Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: GameColors.textLight, size: small ? 18 : 26),
                      SizedBox(width: small ? 8 : 12),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: GameColors.textLight,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                        fontSize: small ? 14 : 22,
                        shadows: const [
                          Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
