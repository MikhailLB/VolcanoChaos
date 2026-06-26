import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/falling_object.dart';
import '../models/level.dart';
import '../models/mineral.dart';
import '../services/progress_service.dart';
import '../utils/constants.dart';
import '../widgets/bomb_sprite.dart';
import '../widgets/lava_button.dart';
import '../widgets/mineral_sprite.dart';
import '../widgets/sort_tube.dart';

enum GamePhase { intro, playing, paused, levelComplete, gameOver }

class GameScreen extends StatefulWidget {
  final int startLevel;

  const GameScreen({super.key, this.startLevel = 1});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  late final AnimationController _fallCtrl;
  late final AnimationController _flyCtrl;
  late final AnimationController _shakeCtrl;
  late final AnimationController _volcanoIdleCtrl;
  late final AnimationController _burstCtrl;
  late final AnimationController _introCtrl;
  late final AnimationController _fbCtrl;

  final math.Random _rng = math.Random();

  GamePhase _phase = GamePhase.intro;

  int _score = 0;
  int _bestScore = 0;
  int _lives = GameConfig.initialLives;
  int _streak = 0;

  late GameLevel _level;
  int _levelNumber = 1;
  int _levelProgress = 0;

  FallingObject? _active;
  MineralType? _flashTubeOk;
  MineralType? _flashTubeFail;

  late Duration _currentFallDuration;
  final Map<MineralType, int> _tubeCounts = {
    for (final t in Minerals.all) t: 0,
  };

  late double _mineralSize;
  late double _tubeWidth;
  late double _tubeGap;
  late double _tubeRowHeight;
  late double _hudHeight;
  late double _volcanoHeight;
  late double _fallStartY;
  late double _fallEndY;
  late double _fallX;
  late Map<MineralType, Offset> _tubeCenters;

  Offset? _flyFrom;
  Offset? _flyTo;
  Offset? _burstPos;

  String? _fbText;
  Color _fbColor = GameColors.glow;

  @override
  void initState() {
    super.initState();
    _fallCtrl = AnimationController(vsync: this);
    _flyCtrl = AnimationController(
      vsync: this,
      duration: GameConfig.flyToTubeDuration,
    );
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _volcanoIdleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _introCtrl = AnimationController(
      vsync: this,
      duration: GameConfig.introDuration,
    );
    _fbCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startLevel(widget.startLevel, resetScore: true);
    });
  }

  @override
  void dispose() {
    _fallCtrl.dispose();
    _flyCtrl.dispose();
    _shakeCtrl.dispose();
    _volcanoIdleCtrl.dispose();
    _burstCtrl.dispose();
    _introCtrl.dispose();
    _fbCtrl.dispose();
    super.dispose();
  }

  void _startLevel(int number, {bool resetScore = false}) {
    _level = GameLevel.forNumber(number);
    setState(() {
      _levelNumber = number;
      _level = GameLevel.forNumber(number);
      _levelProgress = 0;
      _lives = GameConfig.initialLives;
      _streak = 0;
      _currentFallDuration = _level.fallDuration;
      _phase = GamePhase.intro;
      _active = null;
      _flashTubeOk = null;
      _flashTubeFail = null;
      _flyFrom = null;
      _flyTo = null;
      _burstPos = null;
      if (resetScore) _score = 0;
      for (final t in Minerals.all) {
        _tubeCounts[t] = 0;
      }
    });

    _introCtrl.forward(from: 0).whenComplete(() {
      if (!mounted || _phase != GamePhase.intro) return;
      setState(() => _phase = GamePhase.playing);
      _spawnNext(initial: true);
    });
  }

  FallingObject _rollNext() {
    if (_rng.nextDouble() < _level.hazardChance) {
      return const FallingObject.bomb();
    }
    return FallingObject.mineral(
      Minerals.all[_rng.nextInt(Minerals.all.length)],
    );
  }

  Future<void> _spawnNext({bool initial = false}) async {
    if (!mounted || _phase != GamePhase.playing) return;
    if (!initial) {
      await Future.delayed(GameConfig.nextMineralDelay);
    }
    if (!mounted || _phase != GamePhase.playing) return;

    final next = _rollNext();
    _fallCtrl.duration = _currentFallDuration;
    _fallCtrl.value = 0;

    setState(() {
      _active = next;
      _flyFrom = null;
      _flyTo = null;
    });

    _fallCtrl.forward().whenComplete(() {
      if (!mounted) return;
      if (_fallCtrl.status == AnimationStatus.completed &&
          _active != null &&
          _flyFrom == null) {
        _onMissed();
      }
    });
  }

  void _onTubeTapped(MineralType tubeType) {
    final active = _active;
    if (active == null ||
        _phase != GamePhase.playing ||
        _flyFrom != null ||
        _burstPos != null) {
      return;
    }

    final currentY = _fallStartY + (_fallEndY - _fallStartY) * _fallCtrl.value;
    _fallCtrl.stop();

    // Бомбу нельзя класть в колбу — взрыв и потеря жизни.
    if (active.isBomb) {
      _burstPos = Offset(_fallX, currentY);
      setState(() {
        _active = null;
      });
      _burstCtrl.forward(from: 0).whenComplete(() {
        if (mounted) setState(() => _burstPos = null);
      });
      _showFeedback('BOOM!', GameColors.lavaRed);
      _loseLife();
      return;
    }

    final correct = tubeType == active.mineral;
    _flyFrom = Offset(_fallX, currentY);
    _flyTo = _tubeCenters[tubeType]! - Offset(_mineralSize / 2, _mineralSize / 2);

    setState(() {
      if (correct) {
        _flashTubeOk = tubeType;
      } else {
        _flashTubeFail = tubeType;
      }
    });

    _flyCtrl.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      if (correct) {
        _onCorrect(tubeType);
      } else {
        _onWrong();
      }
    });
  }

  void _onCorrect(MineralType tubeType) {
    final gained = GameConfig.baseScorePerMatch + _streak * 2;
    setState(() {
      _score += gained;
      _streak += 1;
      _levelProgress += 1;
      _tubeCounts[tubeType] = (_tubeCounts[tubeType] ?? 0) + 1;
      _active = null;
      _flashTubeOk = null;
      _flyFrom = null;
      _flyTo = null;
    });
    _showFeedback('+$gained', GameColors.glow);

    _currentFallDuration = Duration(
      milliseconds: math.max(
        GameConfig.minFallDuration.inMilliseconds,
        _currentFallDuration.inMilliseconds -
            GameConfig.speedupPerCorrect.toInt(),
      ),
    );

    if (_levelProgress >= _level.target) {
      _completeLevel();
    } else {
      _spawnNext();
    }
  }

  void _onWrong() {
    setState(() {
      _streak = 0;
      _active = null;
      _flashTubeFail = null;
      _flyFrom = null;
      _flyTo = null;
    });
    _showFeedback('WRONG', GameColors.lavaOrange);
    _loseLife();
  }

  void _onMissed() {
    final active = _active;
    if (active == null) return;

    if (active.isBomb) {
      // Бомбу правильно пропустили — небольшой бонус.
      setState(() {
        _score += GameConfig.dodgeBonus;
        _active = null;
      });
      _showFeedback('+${GameConfig.dodgeBonus} DODGED', GameColors.glow);
      _spawnNext();
      return;
    }

    setState(() {
      _streak = 0;
      _active = null;
    });
    _showFeedback('MISS', GameColors.lavaOrange);
    _loseLife();
  }

  void _loseLife() {
    _shakeCtrl.forward(from: 0);
    setState(() => _lives -= 1);
    if (_lives <= 0) {
      _endGame();
    } else {
      _spawnNext();
    }
  }

  void _showFeedback(String text, Color color) {
    setState(() {
      _fbText = text;
      _fbColor = color;
    });
    _fbCtrl.forward(from: 0);
  }

  int get _stars {
    if (_lives >= 3) return 3;
    if (_lives == 2) return 2;
    return 1;
  }

  void _completeLevel() {
    _fallCtrl.stop();
    setState(() {
      _phase = GamePhase.levelComplete;
      _active = null;
      if (_score > _bestScore) _bestScore = _score;
    });
    ProgressService.instance.completeLevel(_levelNumber);
    ProgressService.instance.updateBest(_score);
  }

  void _endGame() {
    _fallCtrl.stop();
    setState(() {
      _phase = GamePhase.gameOver;
      _active = null;
      if (_score > _bestScore) _bestScore = _score;
    });
    ProgressService.instance.updateBest(_score);
  }

  void _togglePause() {
    if (_phase == GamePhase.playing) {
      _fallCtrl.stop(canceled: false);
      setState(() => _phase = GamePhase.paused);
    } else if (_phase == GamePhase.paused) {
      setState(() => _phase = GamePhase.playing);
      if (_active != null && _flyFrom == null) {
        _fallCtrl.forward().whenComplete(() {
          if (!mounted) return;
          if (_fallCtrl.status == AnimationStatus.completed &&
              _active != null &&
              _flyFrom == null) {
            _onMissed();
          }
        });
      }
    }
  }

  void _computeLayout(BoxConstraints constraints, EdgeInsets safeArea) {
    final w = constraints.maxWidth;
    final h = constraints.maxHeight;

    const sideMargin = 8.0;
    _tubeGap = 6.0;
    final availableForTubes = w - sideMargin * 2 - _tubeGap * 4;
    _tubeWidth = math.min(76.0, availableForTubes / 5);

    final iconSize = _tubeWidth * 0.78;
    _tubeRowHeight = iconSize + 6 + _tubeWidth * 1.7;

    _hudHeight = 96 + safeArea.top;

    const bottomPadding = 14.0;
    final fallArea = h - _hudHeight - _tubeRowHeight - bottomPadding;
    _volcanoHeight = fallArea * 0.6;
    _mineralSize = math.min(72.0, w * 0.16);

    _fallStartY = _hudHeight + _volcanoHeight * 0.22;
    _fallEndY = _hudHeight + fallArea - _mineralSize - 4;
    _fallX = (w - _mineralSize) / 2;

    final tubesRowTop = h - _tubeRowHeight - bottomPadding;
    final tubeBodyTopY = tubesRowTop + iconSize + 6;
    final tubeMineralAreaCenterY = tubeBodyTopY + _tubeWidth * 1.7 * 0.55;
    final totalTubesWidth = _tubeWidth * 5 + _tubeGap * 4;
    final firstTubeCenterX = (w - totalTubesWidth) / 2 + _tubeWidth / 2;
    _tubeCenters = {};
    for (int i = 0; i < Minerals.all.length; i++) {
      final cx = firstTubeCenterX + i * (_tubeWidth + _tubeGap);
      _tubeCenters[Minerals.all[i]] = Offset(cx, tubeMineralAreaCenterY);
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeArea = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          _computeLayout(constraints, safeArea);
          return AnimatedBuilder(
            animation: _shakeCtrl,
            builder: (context, child) {
              final shake = math.sin(_shakeCtrl.value * math.pi * 8) *
                  (1 - _shakeCtrl.value) *
                  8;
              return Transform.translate(offset: Offset(shake, 0), child: child);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildBackground(),
                _buildVolcano(),
                _buildFalling(),
                _buildFlyingMineral(),
                _buildBurst(),
                _buildTubeRow(),
                _buildFeedback(),
                _buildHud(safeArea),
                if (_phase == GamePhase.intro) _buildIntro(),
                if (_phase == GamePhase.levelComplete) _buildLevelComplete(),
                if (_phase == GamePhase.gameOver) _buildGameOver(),
                if (_phase == GamePhase.paused) _buildPauseOverlay(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBackground() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(AssetPaths.bg, fit: BoxFit.cover),
        Container(color: Colors.black.withValues(alpha: 0.25)),
      ],
    );
  }

  Widget _buildVolcano() {
    return Positioned(
      top: _hudHeight - 4,
      left: 0,
      right: 0,
      height: _volcanoHeight,
      child: AnimatedBuilder(
        animation: _volcanoIdleCtrl,
        builder: (context, child) {
          final t = _volcanoIdleCtrl.value;
          final scale = 1.0 + math.sin(t * math.pi) * 0.025;
          return Transform.scale(scale: scale, child: child);
        },
        child: Center(
          child: Image.asset(AssetPaths.volcano, fit: BoxFit.contain),
        ),
      ),
    );
  }

  Widget _buildFalling() {
    final active = _active;
    if (active == null || _flyFrom != null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _fallCtrl,
      builder: (context, _) {
        final t = _fallCtrl.value;
        final y = _fallStartY + (_fallEndY - _fallStartY) * t;
        final wobble = math.sin(t * math.pi * 3) * 12;
        return Positioned(
          left: _fallX + wobble,
          top: y,
          width: _mineralSize,
          height: _mineralSize,
          child: active.isBomb
              ? _BombBubble(size: _mineralSize)
              : _MineralBubble(type: active.mineral!, size: _mineralSize),
        );
      },
    );
  }

  Widget _buildFlyingMineral() {
    final from = _flyFrom;
    final to = _flyTo;
    final active = _active;
    if (from == null || to == null || active == null || active.mineral == null) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: _flyCtrl,
      builder: (context, _) {
        final t = Curves.easeInQuad.transform(_flyCtrl.value);
        final dx = from.dx + (to.dx - from.dx) * t;
        final dy = from.dy + (to.dy - from.dy) * t;
        final scale = 1.0 - 0.3 * t;
        return Positioned(
          left: dx,
          top: dy,
          width: _mineralSize,
          height: _mineralSize,
          child: Transform.scale(
            scale: scale,
            child: MineralSprite(type: active.mineral!, size: _mineralSize),
          ),
        );
      },
    );
  }

  Widget _buildBurst() {
    final pos = _burstPos;
    if (pos == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _burstCtrl,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_burstCtrl.value);
        final size = _mineralSize * (1 + t * 1.8);
        return Positioned(
          left: pos.dx + _mineralSize / 2 - size / 2,
          top: pos.dy + _mineralSize / 2 - size / 2,
          width: size,
          height: size,
          child: Opacity(
            opacity: (1 - t).clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    GameColors.glow.withValues(alpha: 0.9),
                    GameColors.lavaOrange.withValues(alpha: 0.6),
                    GameColors.lavaRed.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTubeRow() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 14,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 0; i < Minerals.all.length; i++) ...[
            SortTube(
              type: Minerals.all[i],
              count: _tubeCounts[Minerals.all[i]] ?? 0,
              width: _tubeWidth,
              flash: _flashTubeOk == Minerals.all[i],
              highlight: _flashTubeFail == Minerals.all[i],
              onTap: () => _onTubeTapped(Minerals.all[i]),
            ),
            if (i != Minerals.all.length - 1) SizedBox(width: _tubeGap),
          ],
        ],
      ),
    );
  }

  Widget _buildFeedback() {
    final text = _fbText;
    if (text == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _fbCtrl,
      builder: (context, _) {
        final t = _fbCtrl.value;
        if (t == 0 || t == 1) return const SizedBox.shrink();
        return Positioned(
          left: 0,
          right: 0,
          top: _fallEndY - 40 - t * 40,
          child: Opacity(
            opacity: (1 - t).clamp(0.0, 1.0),
            child: Center(
              child: Text(
                text,
                style: TextStyle(
                  color: _fbColor,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 6, offset: Offset(0, 2)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHud(EdgeInsets safeArea) {
    return Positioned(
      top: safeArea.top + 6,
      left: 0,
      right: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            Row(
              children: [
                _HudPill(
                  icon: Icons.star_rounded,
                  label: 'SCORE',
                  value: _score.toString(),
                  color: GameColors.glow,
                ),
                const SizedBox(width: 8),
                _HudPill(
                  icon: Icons.local_fire_department_rounded,
                  label: 'COMBO',
                  value: 'x${1 + _streak}',
                  color: GameColors.lavaOrange,
                ),
                const Spacer(),
                _LivesIndicator(lives: _lives),
                const SizedBox(width: 8),
                Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: const CircleBorder(
                    side: BorderSide(color: GameColors.lavaOrange, width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _phase == GamePhase.playing || _phase == GamePhase.paused
                        ? _togglePause
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        _phase == GamePhase.paused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        color: GameColors.textLight,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _LevelProgressBar(
              level: _levelNumber,
              progress: _levelProgress,
              target: _level.target,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntro() {
    return AnimatedBuilder(
      animation: _introCtrl,
      builder: (context, _) {
        final t = _introCtrl.value;
        final appear = Curves.easeOutBack.transform((t / 0.4).clamp(0.0, 1.0));
        final fade = t < 0.8 ? 1.0 : (1 - (t - 0.8) / 0.2);
        return Positioned.fill(
          child: Container(
            color: Colors.black.withValues(alpha: 0.6 * fade),
            child: Center(
              child: Opacity(
                opacity: fade.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.6 + appear * 0.4,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'LEVEL',
                        style: TextStyle(
                          color: GameColors.textLight,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 6,
                        ),
                      ),
                      Text(
                        '$_levelNumber',
                        style: const TextStyle(
                          color: GameColors.lavaOrange,
                          fontSize: 90,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                          shadows: [
                            Shadow(color: Colors.black, blurRadius: 12, offset: Offset(0, 4)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sort ${_level.target} • Dodge the bombs!',
                        style: const TextStyle(
                          color: GameColors.textLight,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLevelComplete() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.72),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'LEVEL COMPLETE',
                style: TextStyle(
                  color: GameColors.glow,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  shadows: [
                    Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _StarsRow(stars: _stars),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GameColors.lavaOrange, width: 2),
                ),
                child: Text(
                  'SCORE: $_score',
                  style: const TextStyle(
                    color: GameColors.textLight,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              LavaButton(
                label: 'NEXT LEVEL',
                icon: Icons.arrow_forward_rounded,
                onPressed: () => _startLevel(_levelNumber + 1),
              ),
              const SizedBox(height: 12),
              LavaButton(
                label: 'MENU',
                icon: Icons.home_rounded,
                width: 200,
                height: 54,
                small: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPauseOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.55),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'PAUSED',
                style: TextStyle(
                  color: GameColors.textLight,
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 20),
              LavaButton(
                label: 'RESUME',
                icon: Icons.play_arrow_rounded,
                onPressed: _togglePause,
              ),
              const SizedBox(height: 12),
              LavaButton(
                label: 'MENU',
                icon: Icons.home_rounded,
                width: 200,
                height: 54,
                small: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGameOver() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.72),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'GAME OVER',
                style: TextStyle(
                  color: GameColors.lavaOrange,
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                  shadows: [
                    Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GameColors.lavaOrange, width: 2),
                ),
                child: Column(
                  children: [
                    Text(
                      'REACHED LEVEL $_levelNumber',
                      style: const TextStyle(
                        color: GameColors.textLight,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'SCORE: $_score',
                      style: const TextStyle(
                        color: GameColors.textLight,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'BEST: $_bestScore',
                      style: const TextStyle(
                        color: GameColors.glow,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              LavaButton(
                label: 'RETRY LEVEL',
                icon: Icons.refresh_rounded,
                onPressed: () => _startLevel(_levelNumber),
              ),
              const SizedBox(height: 12),
              LavaButton(
                label: 'FROM LEVEL 1',
                icon: Icons.replay_rounded,
                width: 200,
                height: 54,
                small: true,
                onPressed: () => _startLevel(1, resetScore: true),
              ),
              const SizedBox(height: 12),
              LavaButton(
                label: 'MENU',
                icon: Icons.home_rounded,
                width: 200,
                height: 54,
                small: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MineralBubble extends StatelessWidget {
  final MineralType type;
  final double size;
  const _MineralBubble({required this.type, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Minerals.of(type).tint.withValues(alpha: 0.6),
            blurRadius: 18,
            spreadRadius: 2,
          ),
        ],
      ),
      child: MineralSprite(type: type, size: size),
    );
  }
}

class _BombBubble extends StatelessWidget {
  final double size;
  const _BombBubble({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: GameColors.lavaRed.withValues(alpha: 0.7),
            blurRadius: 22,
            spreadRadius: 3,
          ),
        ],
      ),
      child: BombSprite(size: size * 1.1),
    );
  }
}

class _StarsRow extends StatelessWidget {
  final int stars;
  const _StarsRow({required this.stars});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Transform.translate(
              offset: Offset(0, i == 1 ? -12 : 0),
              child: Icon(
                i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                size: i == 1 ? 72 : 60,
                color: i < stars ? GameColors.glow : Colors.white24,
                shadows: const [
                  Shadow(color: Colors.black, blurRadius: 8, offset: Offset(0, 3)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _LevelProgressBar extends StatelessWidget {
  final int level;
  final int progress;
  final int target;
  const _LevelProgressBar({
    required this.level,
    required this.progress,
    required this.target,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = target == 0 ? 0.0 : (progress / target).clamp(0.0, 1.0);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GameColors.lavaOrange, width: 1.5),
          ),
          child: Text(
            'LVL $level',
            style: const TextStyle(
              color: GameColors.textLight,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Stack(
            children: [
              Container(
                height: 16,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
              ),
              FractionallySizedBox(
                widthFactor: fraction,
                child: Container(
                  height: 16,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      colors: [GameColors.glow, GameColors.lavaOrange],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 16,
                child: Center(
                  child: Text(
                    '$progress / $target',
                    style: const TextStyle(
                      color: GameColors.textLight,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HudPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _HudPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.95), width: 2),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  height: 1,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: GameColors.textLight,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LivesIndicator extends StatelessWidget {
  final int lives;
  const _LivesIndicator({required this.lives});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GameColors.lavaRed, width: 2),
        boxShadow: [
          BoxShadow(color: GameColors.lavaRed.withValues(alpha: 0.35), blurRadius: 10),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < GameConfig.initialLives; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Icon(
                i < lives ? Icons.favorite : Icons.favorite_border,
                color: GameColors.lavaRed,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}
