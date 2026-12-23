import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../core/models/exchange_outcome.dart';
import '../core/models/exchange_record.dart';
import '../core/models/fight_state.dart';
import '../providers/fight_provider.dart';
import '../theme/tokens.dart';
import 'components/effects.dart';
import 'components/fighter.dart';
import 'components/ring.dart';
import 'components/boxer_art.dart';
import 'components/character.dart';
import 'components/shadow.dart';
import 'fight_controller.dart';
import 'tuning.dart';

/// The scene: ring, fighter and shadow, reacting to the controller's events.
/// It only draws and animates; it never decides an outcome.
class FightWorld extends PositionComponent {
  FightWorld({required this.controller, required this.palette, required String struggleId, this.reduceMotion = false, this.render3d = false, BoxerLook look = Fighter.standardLook})
      : shadow = Shadow(shape: ShadowShape.forId(struggleId), palette: palette, reduceMotion: reduceMotion, character: CharacterSpec.forId(struggleId)),
        fighter = Fighter(palette: palette, reduceMotion: reduceMotion, look: look),
        ring = Ring(palette: palette);

  final FightController controller;
  final AppPalette palette;
  final bool reduceMotion;

  /// A 3D view draws the ring and both boxers; this world keeps the effects.
  /// It turns false if the 3D scene cannot be shown ([showTwoD]).
  bool render3d;
  final Ring ring;
  final Fighter fighter;
  final Shadow shadow;

  StreamSubscription<FightEvent>? _sub;
  final List<_Timer> _timers = <_Timer>[];
  int _lastRises = 0;
  bool _ended = false;
  double _clockMs = 0;
  double _lastEffectMs = -1000;

  /// Footwork: the boxers sway all the time, step in on a punch and are pushed
  /// back by one; both settle back by themselves.
  double _stepIn = 0;
  double _pushBack = 0;
  double _approach = 0;
  Vector2 _fighterBase = Vector2.zero();
  Vector2 _shadowBase = Vector2.zero();
  double _shakeMs = 0;
  static const double _shakeTotalMs = 260;

  /// Impact feel (all off with Reduce Motion): a hit freezes the action for a
  /// few frames, a knockout plays in slow motion, big hits punch the camera in
  /// and a knockout flashes white.
  double _freezeMs = 0;
  double _slowMs = 0;
  double _zoom = 0;
  double _zoomGoal = 0;
  double _whiteMs = 0;
  static const double _whiteTotalMs = 320;

  /// 0 to 1: how strong the white knock-out flash is now.
  double get whiteFlash => (_whiteMs / _whiteTotalMs).clamp(0.0, 1.0);

  /// How fast the world runs now: 1, slower in a knockout, nearly stopped in a hit-stop.
  /// The 3D boxers scale their animation by it.
  double _timeScale = 1;
  double get timeScale => _timeScale;

  /// How far the camera is punched in (0 = none), for tests.
  double get zoom => _zoom;

  /// Real milliseconds of hit-stop still to run, for tests.
  double get freezeLeftMs => _freezeMs;

  void _hitStop(double ms, {double zoom = 0}) {
    if (reduceMotion) {
      return;
    }
    _freezeMs = math.max(_freezeMs, ms);
    _zoomGoal = math.max(_zoomGoal, zoom);
  }

  Vector2 get _shadowFeet => shadow.position + Vector2(0, 0);
  Vector2 get _fighterFeet => fighter.position + Vector2(0, 0);

  void _knockOutFx() {
    shadow.knockDown();
    _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
    _spawn(EffectKind.dust, _shadowFeet, palette.hairline, radius: shadow.size.y * 0.6);
    _spawn(EffectKind.sweat, _shadowCenter, const Color(0xFFFFFFFF), radius: shadow.size.y * 0.5);
    if (!reduceMotion) {
      _hitStop(150, zoom: 0.10);
      _slowMs = 900;
      _whiteMs = _whiteTotalMs;
      _shakeMs = _shakeTotalMs * 1.8;
    }
  }

  /// A red flash over the scene while a hit on the player is felt.
  double _hurtFlashMs = 0;
  static const double _hurtFlashTotalMs = 320;

  /// 0 to 1: how strong the red flash is now (for the HUD overlay and tests).
  double get hurtFlash => (_hurtFlashMs / _hurtFlashTotalMs).clamp(0.0, 1.0);

  FightProvider get _fight => controller.fight;

  @override
  Future<void> onLoad() async {
    fighter.hidden = render3d;
    shadow.hidden = render3d;
    await addAll(<Component>[if (!render3d) ring, shadow, fighter, _HurtFlash(this), _WhiteFlash(this)]);
    _layout();
  }

  /// The 3D scene could not be shown: draw the ring and both boxers here instead.
  void showTwoD() {
    if (!render3d) {
      return;
    }
    render3d = false;
    fighter.hidden = false;
    shadow.hidden = false;
    if (!ring.isMounted) {
      ring.priority = -10;
      add(ring);
    }
    _layout();
  }

  @override
  void onMount() {
    super.onMount();
    _sub = controller.events.listen(_onEvent);
  }

  @override
  void onRemove() {
    unawaited(_sub?.cancel());
    super.onRemove();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
    _layout();
  }

  void _layout() {
    ring.size = size;
    final double figH = math.min(size.y * GameTuning.figureHeight, size.x * GameTuning.figureMaxWidth);
    final double floor = size.y * GameTuning.floorY;
    final double sep = figH * GameTuning.separation;
    _fighterBase = Vector2(size.x / 2 - sep / 2, floor);
    _shadowBase = Vector2(size.x / 2 + sep / 2, floor);
    fighter
      ..size = Vector2(figH * 0.9, figH)
      ..anchor = Anchor.bottomCenter
      ..position = _fighterBase.clone();
    shadow
      ..size = Vector2(figH * 1.2, figH)
      ..anchor = Anchor.bottomCenter
      ..position = _shadowBase.clone();
  }

  void _later(double ms, void Function() action) => _timers.add(_Timer(ms, action));

  void _spawn(EffectKind kind, Vector2 at, Color color, {double radius = 60}) {
    add(Effect(kind: kind, color: color, reduceMotion: reduceMotion, radius: radius)..position = at);
  }

  Vector2 get _shadowCenter => shadow.position + Vector2(-shadow.size.y * 0.05, -shadow.size.y * 0.78);
  Vector2 get _fighterChest => fighter.position + Vector2(0, -fighter.size.y * 0.62);

  void _onEvent(FightEvent e) {
    switch (e) {
      case TelegraphStarted():
        shadow.tell(0);
      case ResponseRegistered(:final Response response, :final Quality quality):
        if (response == Response.guard) {
          fighter.show(FighterPose.guard);
        } else if (response == Response.slip) {
          fighter.show(FighterPose.slip);
        }
        if (quality == Quality.perfect) {
          _spawn(EffectKind.perfect, _fighterChest, palette.success, radius: fighter.size.y * 0.5);
        }
      case OpeningOpened():
        {}
      case GuardRaised():
        shadow.guard(true);
      case GuardDropped():
        shadow.guard(false);
      case SecondWindUsed():
        fighter.show(FighterPose.idle);
        _spawn(EffectKind.stars, _fighterChest, palette.success, radius: fighter.size.y * 0.5);
        _spawn(EffectKind.perfect, _fighterChest, palette.success, radius: fighter.size.y * 0.7);
      case PlayerPunched(:final bool left, :final bool blocked):
        fighter.show(left ? FighterPose.jab : FighterPose.combo, holdMs: 150);
        _stepIn = fighter.size.y * GameTuning.stepInShare;
        if (!blocked) {
          _pushBack = fighter.size.y * GameTuning.pushBackShare;
          shadow.flinch(heavy: 0.2);
          _hitStop(45, zoom: 0.015);
          _spawn(EffectKind.sweat, _shadowCenter, const Color(0xFFFFFFFF), radius: shadow.size.y * 0.25);
        } else {
          _hitStop(20);
        }
        if (_clockMs - _lastEffectMs >= GameTuning.tapEffectGapMs) {
          _lastEffectMs = _clockMs;
          _spawn(blocked ? EffectKind.perfect : EffectKind.impact, _shadowCenter, blocked ? palette.hairline : palette.accent, radius: shadow.size.y * 0.2);
        }
        _shakeMs = _shakeTotalMs * (blocked ? 0.1 : 0.25);
        _checkEnd();
      case PlayerUppercut(:final bool throughGuard):
        fighter.show(FighterPose.uppercut, holdMs: 460);
        _stepIn = fighter.size.y * GameTuning.stepInShare * 1.3;
        _pushBack = fighter.size.y * GameTuning.pushBackShare * 1.8;
        _later(GameTuning.punchImpactMs, () {
          shadow.flinch(heavy: 0.7);
          _hitStop(80, zoom: 0.04);
          _spawn(EffectKind.impact, _shadowCenter, palette.warning, radius: shadow.size.y * 0.35);
          _spawn(EffectKind.sweat, _shadowCenter, const Color(0xFFFFFFFF), radius: shadow.size.y * 0.35);
          if (throughGuard) {
            _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
          }
        });
        _shakeMs = _shakeTotalMs * 1.0;
        _checkEnd();
      case PowerPunched():
        fighter.show(FighterPose.combo, holdMs: 520);
        _stepIn = fighter.size.y * GameTuning.stepInShare * 1.6;
        _pushBack = fighter.size.y * GameTuning.pushBackShare * 2.4;
        _spawn(EffectKind.speed, fighter.position + Vector2(fighter.size.y * 0.2, -fighter.size.y * 0.6), const Color(0xFFFFFFFF), radius: fighter.size.y * 0.5);
        _later(GameTuning.lungeMs * 0.8, () {
          shadow.flinch(heavy: 1);
          _hitStop(110, zoom: 0.06);
          _spawn(EffectKind.impact, _shadowCenter, palette.warning, radius: shadow.size.y * 0.45);
          _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.35);
          _spawn(EffectKind.sweat, _shadowCenter, const Color(0xFFFFFFFF), radius: shadow.size.y * 0.45);
          _spawn(EffectKind.dust, _shadowFeet, palette.hairline, radius: shadow.size.y * 0.5);
        });
        _shakeMs = _shakeTotalMs * 1.6;
        _checkEnd();
      case ExchangeResolved(:final ExchangeRecord record):
        _onResolved(record);
      case FightPaused():
        {}
      case FightResumed():
        fighter.show(FighterPose.idle);
        if (shadow.state == ShadowState.tell) {
          shadow.settle();
        }
    }
  }

  /// True once the bout is won (the 3D view makes the player cheer).
  bool get victory => _ended;

  /// A punch may end the bout (or knock a resilient struggle down once).
  void _checkEnd() {
    final FightView? v = _fight.value;
    if (v == null) {
      return;
    }
    if (v.finished && v.won && !_ended) {
      _ended = true;
      _later(GameTuning.lungeMs + 100, _knockOutFx);
      _later(GameTuning.lungeMs + 100 + GameTuning.koLieMs, shadow.dissolve);
    } else if (v.state.struggleRises > _lastRises) {
      _lastRises = v.state.struggleRises;
      _later(GameTuning.lungeMs + 100, _knockOutFx);
      _later(GameTuning.lungeMs + 100 + GameTuning.riseLieMs, shadow.rise);
    }
  }

  void _onResolved(ExchangeRecord r) {
    final FightView? v = _fight.value;
    shadow.lunge();
    if (r.outcome.damageTaken > 0 || (r.counter != OpeningAction.none && r.outcome.damageDealt > 0)) {
      _shakeMs = _shakeTotalMs;
    }
    if (r.outcome.damageTaken > 0) {
      _spawn(EffectKind.impact, _fighterChest, palette.error, radius: fighter.size.y * 0.45);
      fighter.show(FighterPose.hit);
      _hitStop(90, zoom: 0.03);
      _spawn(EffectKind.sweat, _fighterChest, const Color(0xFFFFFFFF), radius: fighter.size.y * 0.4);
      _spawn(EffectKind.dust, _fighterFeet, palette.hairline, radius: fighter.size.y * 0.45);
      _pushBack = 0;
      _stepIn = -fighter.size.y * GameTuning.hitKnockShare;
      _hurtFlashMs = _hurtFlashTotalMs;
    }
    if (r.counter != OpeningAction.none && r.outcome.damageDealt > 0) {
      fighter.show(r.counter == OpeningAction.combo ? FighterPose.combo : FighterPose.jab);
      _later(GameTuning.lungeMs, () {
        shadow.flinch(heavy: 0.5);
        _hitStop(60, zoom: 0.02);
        _spawn(EffectKind.impact, _shadowCenter, palette.accent, radius: shadow.size.y * 0.3);
      });
    }
    if (v == null) {
      return;
    }
    if (v.state.struggleRises > _lastRises) {
      _lastRises = v.state.struggleRises;
      _later(GameTuning.lungeMs + 100, _knockOutFx);
      _later(GameTuning.lungeMs + 100 + GameTuning.riseLieMs, shadow.rise);
    }
    if (v.state.phase == FightPhase.tenCount || (v.finished && !v.won)) {
      if (fighter.pose != FighterPose.down) {
        fighter.show(FighterPose.down);
      }
    }
    if (v.finished && v.won) {
      _later(GameTuning.lungeMs + 100, _knockOutFx);
      _later(GameTuning.lungeMs + 100 + GameTuning.koLieMs, shadow.dissolve);
    }
  }

  void _footwork(double dt) {
    final double decay = math.pow(0.0005, dt).toDouble();
    _stepIn *= decay;
    _pushBack *= decay;
    if (reduceMotion || fighter.size.y <= 0) {
      return;
    }
    final double h = fighter.size.y;
    final double t = _clockMs / 1000;
    // Both boxers drift round the ring together, sway on their own, bounce on
    // their feet, and the opponent closes in during his tell.
    final double circle = math.sin(t * 0.45) * size.x * 0.05;
    final double sway = math.sin(t * 2.1) * h * GameTuning.swayShare;
    final double sway2 = math.sin(t * 1.7 + 1.3) * h * GameTuning.swayShare;
    final double bobA = math.sin(t * 7.0).abs() * h * 0.02;
    final double bobB = math.sin(t * 6.2 + 0.8).abs() * h * 0.02;
    final double goal = controller.phase == ControllerPhase.waitingResponse ? controller.telegraphProgress * h * GameTuning.approachShare : 0;
    _approach += (goal - _approach) * math.min(1.0, dt * 10);
    fighter.position = Vector2(_fighterBase.x + circle + sway + _stepIn, _fighterBase.y - bobA);
    shadow.position = Vector2(_shadowBase.x + circle + sway2 + _pushBack - _approach, _shadowBase.y - bobB);
  }

  @override
  void update(double dt) {
    final double realDt = dt;
    // Hit-stop and slow motion bend the world's own clock; real time still
    // runs the freeze itself.
    double scale = 1;
    if (!reduceMotion) {
      if (_freezeMs > 0) {
        _freezeMs = math.max(0, _freezeMs - realDt * 1000);
        scale = 0.03;
      } else if (_slowMs > 0) {
        _slowMs = math.max(0, _slowMs - realDt * 1000);
        scale = 0.35;
      }
    }
    _timeScale = scale;
    final double sdt = realDt * scale;
    super.update(sdt);
    _clockMs += sdt * 1000;
    _footwork(sdt);
    if (_hurtFlashMs > 0) {
      _hurtFlashMs = (_hurtFlashMs - sdt * 1000).clamp(0.0, _hurtFlashTotalMs);
    }
    if (_whiteMs > 0) {
      _whiteMs = (_whiteMs - realDt * 1000).clamp(0.0, _whiteTotalMs);
    }
    double shakeX = 0;
    double shakeY = 0;
    if (_shakeMs > 0 && !reduceMotion) {
      _shakeMs = (_shakeMs - sdt * 1000).clamp(0.0, _shakeTotalMs * 2);
      final double k = math.min(1.0, _shakeMs / _shakeTotalMs);
      shakeX = math.sin(_shakeMs * 0.12) * 11 * k;
      shakeY = math.cos(_shakeMs * 0.17) * 7 * k;
    }
    // The camera punches in on a big hit and eases back out.
    _zoomGoal *= math.pow(0.03, realDt).toDouble();
    _zoom += (_zoomGoal - _zoom) * math.min(1.0, realDt * 16);
    final double z = reduceMotion || _zoom < 0.0005 ? 1 : 1 + _zoom;
    this.scale = Vector2.all(z);
    position = Vector2(-size.x * (z - 1) / 2 + shakeX, -size.y * 0.55 * (z - 1) + shakeY);
    if (controller.phase == ControllerPhase.waitingResponse) {
      shadow.tell(controller.telegraphProgress);
    }
    final double ms = sdt * 1000;
    for (final _Timer t in List<_Timer>.of(_timers)) {
      t.left -= ms;
      if (t.left <= 0) {
        _timers.remove(t);
        t.action();
      }
    }
  }
}

/// The red flash drawn over the scene when a punch lands on the player.
class _HurtFlash extends PositionComponent {
  _HurtFlash(this.world) : super(priority: 1000);

  final FightWorld world;

  @override
  void render(Canvas canvas) {
    final double a = world.hurtFlash;
    if (a <= 0 || world.size.x <= 0) {
      return;
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, world.size.x, world.size.y), Paint()..color = const Color(0xFFD32F2F).withValues(alpha: 0.38 * a));
  }
}

/// A white flash over the scene on the knock-out.
class _WhiteFlash extends PositionComponent {
  _WhiteFlash(this.world) : super(priority: 1001);

  final FightWorld world;

  @override
  void render(Canvas canvas) {
    final double a = world.whiteFlash;
    if (a <= 0 || world.size.x <= 0) {
      return;
    }
    canvas.drawRect(Rect.fromLTWH(-40, -40, world.size.x + 80, world.size.y + 80), Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7 * a));
  }
}

class _Timer {
  _Timer(this.left, this.action);

  double left;
  final void Function() action;
}
