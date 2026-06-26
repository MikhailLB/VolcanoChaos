import 'mineral.dart';

enum FallingKind { mineral, bomb }

/// Объект, падающий из вулкана: либо минерал (нужно отсортировать в колбу),
/// либо лавовая бомба (нужно пропустить — не трогать колбы).
class FallingObject {
  final FallingKind kind;
  final MineralType? mineral;

  const FallingObject.mineral(MineralType this.mineral) : kind = FallingKind.mineral;
  const FallingObject.bomb()
      : kind = FallingKind.bomb,
        mineral = null;

  bool get isBomb => kind == FallingKind.bomb;
  bool get isMineral => kind == FallingKind.mineral;
}
