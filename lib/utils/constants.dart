import 'package:flutter/material.dart';

class GameColors {
  static const Color lavaOrange = Color(0xFFFF7B1A);
  static const Color lavaRed = Color(0xFFE53935);
  static const Color lavaDeep = Color(0xFFB71C1C);
  static const Color stoneDark = Color(0xFF2B2018);
  static const Color stoneLight = Color(0xFF4E3D31);
  static const Color glow = Color(0xFFFFC107);
  static const Color textLight = Color(0xFFFFF1DD);
}

class GameConfig {
  static const int initialLives = 3;
  static const int baseScorePerMatch = 10;
  static const int dodgeBonus = 5;
  static const Duration minFallDuration = Duration(milliseconds: 1200);
  static const Duration nextMineralDelay = Duration(milliseconds: 350);
  static const Duration flyToTubeDuration = Duration(milliseconds: 350);
  static const Duration introDuration = Duration(milliseconds: 1300);
  static const double speedupPerCorrect = 60.0;
}

class AssetPaths {
  static const bg = 'assets/bg.webp';
  static const gameName = 'assets/game_name.png';
  static const tube = 'assets/glass_tube_container.webp';
  static const loadingVertical = 'assets/Vertical_LoadingScreen.webp';
  static const loadingHorizontal = 'assets/Horizontal_LoadingScreen.webp';
  static const icon = 'assets/icon.png';
  static const volcano = 'assets/volcano_character.webp';

  static const mineralRuby = 'assets/minerals/ruby.png';
  static const mineralEmerald = 'assets/minerals/emerald.png';
  static const mineralSapphire = 'assets/minerals/sapphire.png';
  static const mineralObsidian = 'assets/minerals/obsidian.png';
  static const mineralGold = 'assets/minerals/gold.png';
}
