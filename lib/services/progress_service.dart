import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Хранит и отдаёт прогресс игрока (разблокированные уровни и рекорды).
/// Синглтон, инициализируется один раз при старте приложения.
class ProgressService {
  ProgressService._();
  static final ProgressService instance = ProgressService._();

  static const _keyUnlocked = 'unlocked_level';
  static const _keyBest = 'best_score';

  late SharedPreferences _prefs;
  bool _ready = false;

  /// Наибольший доступный уровень (стартует с 1).
  final ValueNotifier<int> maxUnlocked = ValueNotifier(1);

  /// Рекордный счёт за все сессии.
  final ValueNotifier<int> bestScore = ValueNotifier(0);

  Future<void> init() async {
    if (_ready) return;
    _prefs = await SharedPreferences.getInstance();
    maxUnlocked.value = _prefs.getInt(_keyUnlocked) ?? 1;
    bestScore.value = _prefs.getInt(_keyBest) ?? 0;
    _ready = true;
  }

  /// Вызывается при прохождении уровня [number].
  Future<void> completeLevel(int number) async {
    if (number >= maxUnlocked.value) {
      maxUnlocked.value = number + 1;
      await _prefs.setInt(_keyUnlocked, maxUnlocked.value);
    }
  }

  Future<void> updateBest(int score) async {
    if (score > bestScore.value) {
      bestScore.value = score;
      await _prefs.setInt(_keyBest, score);
    }
  }
}
