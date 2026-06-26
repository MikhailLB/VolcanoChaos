import 'package:flutter/material.dart';

import '../models/mineral.dart';

class MineralSprite extends StatelessWidget {
  final MineralType type;
  final double size;

  const MineralSprite({super.key, required this.type, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      Minerals.of(type).asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
