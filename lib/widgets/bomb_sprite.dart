import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Лавовая бомба — опасный объект, который нужно пропустить.
/// Рисуется полностью кодом, без ассетов.
class BombSprite extends StatelessWidget {
  final double size;

  const BombSprite({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BombPainter(),
    );
  }
}

class _BombPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s * 0.56);
    final r = s * 0.40;

    // Внешнее свечение опасности.
    final glow = Paint()
      ..color = const Color(0xFFFF5722).withValues(alpha: 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.07);
    canvas.drawCircle(c, r * 1.05, glow);

    // Тело — тёмный вулканический камень с радиальным градиентом.
    final body = Paint()
      ..shader = RadialGradient(
        colors: const [Color(0xFF54423A), Color(0xFF2A1B16), Color(0xFF160D0A)],
        stops: const [0.0, 0.6, 1.0],
      ).createShader(
        Rect.fromCircle(
          center: c.translate(-r * 0.25, -r * 0.25),
          radius: r * 1.25,
        ),
      );
    canvas.drawCircle(c, r, body);

    // Раскалённые трещины.
    final crack = Paint()
      ..color = const Color(0xFFFF8A2B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.012);

    final rnd = math.Random(7);
    for (int i = 0; i < 3; i++) {
      final a = (i / 3) * math.pi * 2 + 0.6;
      final p = Path()..moveTo(c.dx, c.dy);
      var cur = c;
      for (int j = 0; j < 3; j++) {
        final len = r * (0.32 + j * 0.18);
        final aa = a + (rnd.nextDouble() - 0.5) * 0.8;
        cur = c + Offset(math.cos(aa), math.sin(aa)) * len;
        p.lineTo(cur.dx, cur.dy);
      }
      canvas.drawPath(p, crack);
    }

    // Светящееся ядро.
    final core = Paint()
      ..shader = RadialGradient(
        colors: const [Color(0xFFFFD54F), Color(0x00FF7043)],
      ).createShader(Rect.fromCircle(center: c, radius: r * 0.45));
    canvas.drawCircle(c, r * 0.45, core);

    // Блик.
    final hl = Paint()..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawCircle(c.translate(-r * 0.38, -r * 0.4), r * 0.18, hl);

    // Фитиль.
    final fuse = Paint()
      ..color = const Color(0xFF6D4C41)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.035
      ..strokeCap = StrokeCap.round;
    final fusePath = Path()
      ..moveTo(c.dx + r * 0.1, c.dy - r * 0.95)
      ..quadraticBezierTo(
        c.dx + r * 0.55, c.dy - r * 1.25,
        c.dx + r * 0.3, c.dy - r * 1.5,
      );
    canvas.drawPath(fusePath, fuse);

    // Искра на конце фитиля.
    final sparkCenter = Offset(c.dx + r * 0.3, c.dy - r * 1.5);
    final sparkGlow = Paint()
      ..color = const Color(0xFFFFEB3B).withValues(alpha: 0.9)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03);
    canvas.drawCircle(sparkCenter, s * 0.06, sparkGlow);
    canvas.drawCircle(
      sparkCenter,
      s * 0.035,
      Paint()..color = const Color(0xFFFFF59D),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
