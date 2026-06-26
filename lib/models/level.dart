import 'dart:math' as math;

/// Описание одного уровня. Уровни генерируются процедурно, поэтому игра
/// бесконечная, но сложность плавно растёт.
class GameLevel {
  final int number;

  /// Сколько минералов нужно правильно отсортировать, чтобы пройти уровень.
  final int target;

  /// Базовая длительность падения объекта на этом уровне (чем меньше — тем быстрее).
  final Duration fallDuration;

  /// Вероятность, что вместо минерала упадёт опасная лавовая бомба (0..1).
  final double hazardChance;

  const GameLevel({
    required this.number,
    required this.target,
    required this.fallDuration,
    required this.hazardChance,
  });

  static GameLevel forNumber(int n) {
    final fallMs = math.max(1400, 4000 - (n - 1) * 220);
    final target = 8 + (n - 1) * 2;
    final hazard = math.min(0.40, 0.07 + (n - 1) * 0.025);
    return GameLevel(
      number: n,
      target: target,
      fallDuration: Duration(milliseconds: fallMs),
      hazardChance: hazard,
    );
  }
}
