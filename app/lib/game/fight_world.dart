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
import 'components/character.dart';
import 'components/shadow.dart';
import 'fight_controller.dart';
import 'tuning.dart';

/// The scene: ring, fighter and shadow, reacting to the controller's events.
/// It only draws and animates; it never decides an outcome.
class FightWorld extends PositionComponent {
  FightWorld({required this.controller, required this.palette, required String struggleId, this.reduceMotion = false})
      : shadow = Shadow(shape: ShadowShape.forId(struggleId), palette: palette, reduceMotion: reduceMotion, character: CharacterSpec.forId(struggleId)),
        fighter = Fighter(palette: palette, reduceMotion: reduceMotion),
        ring = Ring(palette: palette);

  final FightController controller;
  final AppPalette palette;
  final bool reduceMotion;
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
  Vector2 _fighterBase = Vector2.zero();
  Vector2 _shadowBase = Vector2.zero();
  double _shakeMs = 0;
  static const double _shakeTotalMs = 260;

  FightProvider get _fight => controller.fight;

  @override
  Future<void> onLoad() async {
    await addAll(<Component>[ring, shadow, fighter]);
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
      case PlayerPunched(:final bool left):
        fighter.show(left ? FighterPose.jab : FighterPose.combo, holdMs: 150);
        _stepIn = fighter.size.y * GameTuning.stepInShare;
        _pushBack = fighter.size.y * GameTuning.pushBackShare;
        shadow.flinch();
        if (_clockMs - _lastEffectMs >= GameTuning.tapEffectGapMs) {
          _lastEffectMs = _clockMs;
          _spawn(EffectKind.impact, _shadowCenter, palette.accent, radius: shadow.size.y * 0.2);
        }
        _shakeMs = _shakeTotalMs * 0.25;
        _checkEnd();
      case PowerPunched():
        fighter.show(FighterPose.combo, holdMs: 520);
        _stepIn = fighter.size.y * GameTuning.stepInShare * 1.6;
        _pushBack = fighter.size.y * GameTuning.pushBackShare * 2.4;
        _later(GameTuning.lungeMs * 0.8, () {
          shadow.flinch();
          _spawn(EffectKind.impact, _shadowCenter, palette.warning, radius: shadow.size.y * 0.45);
          _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.35);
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

  /// A punch may end the bout (or knock a resilient struggle down once).
  void _checkEnd() {
    final FightView? v = _fight.value;
    if (v == null) {
      return;
    }
    if (v.finished && v.won && !_ended) {
      _ended = true;
      _later(GameTuning.lungeMs + 100, () {
        shadow.knockDown();
        _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
      });
      _later(GameTuning.lungeMs + 100 + GameTuning.starsMs * 0.6, shadow.dissolve);
    } else if (v.state.struggleRises > _lastRises) {
      _lastRises = v.state.struggleRises;
      _later(GameTuning.lungeMs + 100, () {
        shadow.knockDown();
        _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
      });
      _later(GameTuning.lungeMs + 100 + GameTuning.defeatLiftMs, shadow.rise);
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
    }
    if (r.counter != OpeningAction.none && r.outcome.damageDealt > 0) {
      fighter.show(r.counter == OpeningAction.combo ? FighterPose.combo : FighterPose.jab);
      _later(GameTuning.lungeMs, () {
        shadow.flinch();
        _spawn(EffectKind.impact, _shadowCenter, palette.accent, radius: shadow.size.y * 0.3);
      });
    }
    if (v == null) {
      return;
    }
    if (v.state.struggleRises > _lastRises) {
      _lastRises = v.state.struggleRises;
      _later(GameTuning.lungeMs + 100, () {
        shadow.knockDown();
        _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
      });
      _later(GameTuning.lungeMs + 100 + GameTuning.defeatLiftMs, shadow.rise);
    }
    if (v.state.phase == FightPhase.tenCount || (v.finished && !v.won)) {
      fighter.show(FighterPose.stagger);
    }
    if (v.finished && v.won) {
      _later(GameTuning.lungeMs + 100, () {
        shadow.knockDown();
        _spawn(EffectKind.stars, _shadowCenter, palette.warning, radius: shadow.size.y * 0.3);
      });
      _later(GameTuning.lungeMs + 100 + GameTuning.starsMs * 0.6, shadow.dissolve);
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
    final double sway = math.sin(t * 2.1) * h * GameTuning.swayShare;
    final double sway2 = math.sin(t * 1.7 + 1.3) * h * GameTuning.swayShare;
    final double bobA = math.sin(t * 7.0).abs() * h * 0.012;
    final double bobB = math.sin(t * 6.2 + 0.8).abs() * h * 0.012;
    fighter.position = Vector2(_fighterBase.x + sway + _stepIn, _fighterBase.y - bobA);
    shadow.position = Vector2(_shadowBase.x + sway2 + _pushBack, _shadowBase.y - bobB);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _clockMs += dt * 1000;
    _footwork(dt);
    if (_shakeMs > 0 && !reduceMotion) {
      _shakeMs = (_shakeMs - dt * 1000).clamp(0.0, _shakeTotalMs);
      final double k = _shakeMs / _shakeTotalMs;
      position = Vector2(math.sin(_shakeMs * 0.12) * 9 * k, math.cos(_shakeMs * 0.17) * 6 * k);
    } else if (position.x != 0 || position.y != 0) {
      position = Vector2.zero();
    }
    if (controller.phase == ControllerPhase.waitingResponse) {
      shadow.tell(controller.telegraphProgress);
    }
    final double ms = dt * 1000;
    for (final _Timer t in List<_Timer>.of(_timers)) {
      t.left -= ms;
      if (t.left <= 0) {
        _timers.remove(t);
        t.action();
      }
    }
  }
}

class _Timer {
  _Timer(this.left, this.action);

  double left;
  final void Function() action;
}
