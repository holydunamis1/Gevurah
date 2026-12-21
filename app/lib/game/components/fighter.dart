import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../theme/tokens.dart';
import '../tuning.dart';
import 'boxer_art.dart';

enum FighterPose { idle, guard, slip, jab, combo, uppercut, stagger, hit, down }

/// The player: a neutral silhouette made of a head, a body and two arms with
/// gloves. Poses blend over [GameTuning.poseBlendMs]. Facing right; the scene
/// does not mirror in right-to-left languages.
class Fighter extends PositionComponent {
  Fighter({required this.palette, this.reduceMotion = false, this.look = standardLook});

  final AppPalette palette;
  final bool reduceMotion;

  /// What the boxer wears.
  BoxerLook look;

  FighterPose _from = FighterPose.idle;
  FighterPose _pose = FighterPose.idle;
  double _poseMs = 0;
  double _holdMs = 0;
  double _clock = 0;

  FighterPose get pose => _pose;

  /// Counts every [show], so a 3D view can replay an animation on a repeated pose.
  int showCount = 0;

  /// True when a 3D view draws this boxer instead.
  bool hidden = false;

  /// 0 when a pose has just begun, 1 once fully blended.
  double get blend => reduceMotion ? 1 : (_poseMs / GameTuning.poseBlendMs).clamp(0.0, 1.0);

  /// Shows a pose, then returns to idle after [holdMs] (a stagger holds longer).
  void show(FighterPose pose, {double? holdMs}) {
    showCount++;
    _from = _pose;
    _pose = pose;
    _poseMs = 0;
    _holdMs = pose == FighterPose.idle ? 0 : pose == FighterPose.down ? double.infinity : (holdMs ?? (pose == FighterPose.stagger ? GameTuning.staggerMs : (pose == FighterPose.hit ? GameTuning.hitMs : GameTuning.poseHoldMs)));
  }

  @override
  void update(double dt) {
    final double ms = dt * 1000;
    _clock += ms;
    _poseMs += ms;
    if (_pose != FighterPose.idle && _poseMs >= _holdMs) {
      show(FighterPose.idle);
    }
  }

  // Each pose: body lean, then the front glove's (x, y) and the back glove's (x, y),
  // all as fractions of the figure's height from the shoulder (y grows downward).
  static const Map<FighterPose, List<double>> _targets = <FighterPose, List<double>>{
    FighterPose.idle: <double>[0.00, 0.20, 0.02, 0.10, 0.08],
    FighterPose.guard: <double>[0.02, 0.12, -0.12, 0.06, -0.10],
    FighterPose.slip: <double>[-0.14, 0.14, 0.00, 0.06, 0.04],
    FighterPose.jab: <double>[0.10, 0.62, -0.02, 0.12, 0.04],
    FighterPose.combo: <double>[0.12, 0.64, -0.02, 0.50, 0.02],
    FighterPose.uppercut: <double>[0.08, 0.30, -0.14, 0.14, 0.06],
    FighterPose.stagger: <double>[-0.12, -0.05, 0.16, -0.10, 0.20],
    FighterPose.hit: <double>[-0.20, 0.02, 0.16, -0.04, 0.18],
    FighterPose.down: <double>[-0.12, -0.05, 0.16, -0.10, 0.20],
  };

  List<double> _lerp() {
    final List<double> a = _targets[_from]!;
    final List<double> b = _targets[_pose]!;
    final double t = blend;
    return <double>[for (int i = 0; i < a.length; i++) a[i] + (b[i] - a[i]) * t];
  }

  /// The blended lean and glove positions, for tests.
  List<double> get shape => _lerp();

  /// How far the body steps towards the opponent in each pose, in figure heights.
  static const Map<FighterPose, double> _steps = <FighterPose, double>{
    FighterPose.idle: 0,
    FighterPose.guard: 0,
    FighterPose.slip: -0.05,
    FighterPose.jab: 0.30,
    FighterPose.combo: 0.34,
    FighterPose.uppercut: 0.24,
    FighterPose.stagger: -0.10,
    FighterPose.hit: -0.14,
    FighterPose.down: -0.10,
  };

  /// The player: big, broad and muscular, in red gloves and gold trunks.
  static const BoxerLook standardLook = BoxerLook(
    skin: Color(0xFFE9A878),
    trunks: Color(0xFFFFC107),
    stripe: Color(0xFFD32F2F),
    glove: Color(0xFFE53935),
    hair: Color(0xFF3E2723),
    headband: Color(0xFFD32F2F),
    build: BoxerBuild(shoulderW: 0.50, waistW: 0.22, legW: 0.10, armW: 0.10, headR: 0.095),
  );

  @override
  void render(Canvas canvas) {
    if (hidden) {
      return;
    }
    final double h = size.y;
    final List<double> s = _lerp();
    final double step = (_steps[_from]! + (_steps[_pose]! - _steps[_from]!) * blend);
    final double bob = reduceMotion || _pose != FighterPose.idle ? 0 : 0.012 * math.sin(_clock / 260);
    canvas.save();
    canvas.translate(size.x / 2, h);
    BoxerArt.paint(
      canvas,
      look,
      BoxerPose(lean: s[0], frontX: s[1], frontY: s[2], backX: s[3], backY: s[4], step: step, hurt: _pose == FighterPose.stagger || _pose == FighterPose.hit || _pose == FighterPose.down, bob: bob),
      h,
    );
    canvas.restore();
  }
}
