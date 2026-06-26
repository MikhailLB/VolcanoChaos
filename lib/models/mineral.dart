import 'package:flutter/material.dart';

import '../utils/constants.dart';

enum MineralType { ruby, emerald, sapphire, obsidian, gold }

class MineralInfo {
  final MineralType type;
  final String name;
  final Color tint;
  final String asset;

  const MineralInfo({
    required this.type,
    required this.name,
    required this.tint,
    required this.asset,
  });
}

class Minerals {
  static const Map<MineralType, MineralInfo> data = {
    MineralType.ruby: MineralInfo(
      type: MineralType.ruby,
      name: 'Ruby',
      tint: Color(0xFFE53935),
      asset: AssetPaths.mineralRuby,
    ),
    MineralType.emerald: MineralInfo(
      type: MineralType.emerald,
      name: 'Emerald',
      tint: Color(0xFF2E7D32),
      asset: AssetPaths.mineralEmerald,
    ),
    MineralType.sapphire: MineralInfo(
      type: MineralType.sapphire,
      name: 'Sapphire',
      tint: Color(0xFF1565C0),
      asset: AssetPaths.mineralSapphire,
    ),
    MineralType.obsidian: MineralInfo(
      type: MineralType.obsidian,
      name: 'Obsidian',
      tint: Color(0xFF424242),
      asset: AssetPaths.mineralObsidian,
    ),
    MineralType.gold: MineralInfo(
      type: MineralType.gold,
      name: 'Gold',
      tint: Color(0xFFFFB300),
      asset: AssetPaths.mineralGold,
    ),
  };

  static MineralInfo of(MineralType t) => data[t]!;
  static List<MineralType> get all => MineralType.values;
}
