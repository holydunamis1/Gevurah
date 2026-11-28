import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/input/input_strategy.dart';
import '../core/models/beat_offset.dart';
import '../core/models/exchange_outcome.dart';
import '../core/models/exchange_record.dart';
import '../core/models/fight_state.dart';
import '../core/models/move_def.dart';
import '../core/ports/audio_port.dart';
import '../core/ports/haptics_port.dart';
import '../core/logic/seeded_rng.dart';
import '../providers/fight_provider.dart';
import 'tuning.dart';

/// Something the scene and HUD react to.
sealed class FightEvent {
  const FightEvent();
}

/// A move's tell began; it lands in [telegraphMs].
class TelegraphStarted extends FightEvent {
  const TelegraphStarted(this.move, this.telegraphMs);

  final MoveDef move;
  final double telegraphMs;
}

/// The player answered. [opening] says an attack window now opens.
class ResponseRegistered extends FightEvent {
  const ResponseRegistered(this.response, this.quality, this.opening);

  final Response response;
  final Quality quality;
  final bool opening;
}

/// The attack window is open.
class OpeningOpened extends FightEvent {
  const OpeningOpened();
}

/// The player's boxer threw a punch of his own between exchanges (the one-tap game).
class PlayerPunched extends FightEvent {
  const PlayerPunched();
}

/// The opponent threw a jab between exchanges (the one-tap game); it is blocked.
class OpponentJabbed extends FightEvent {
  const OpponentJabbed();
}

/// The TAP moment began: the opponent is open for [GameTuning.tapWindowMs].
class TapMomentStarted extends FightEvent {
  const TapMomentStarted();
}

/// The player tapped in the TAP moment: a Power Punch.
class PowerPunched extends FightEvent {
  const PowerPunched();
}

/// The TAP moment is over.
class TapMomentEnded extends FightEvent {
  const TapMomentEnded();
}

/// An exchange was decided.
class ExchangeResolved extends FightEvent {
  const ExchangeResolved(this.record);

  final ExchangeRecord record;
}

enum PauseReason { user, corner, tenCount, finished }

/// The controller stopped and waits: the screen shows a pause, the corner, the
/// ten-count or the result, then calls [FightController.resume] (not for the end).
class FightPaused extends FightEvent {
  const FightPaused(this.reason);

  final PauseReason reason;
}

class FightResumed extends FightEvent {
  const FightResumed();
}

enum ControllerPhase { idle, lead, tapMoment, waitingResponse, opening, settling, resolving, paused }

/// Connects the fight provider to the scene. It owns the one clock the bout
/// runs on (`nowMs`), turns input timestamps into beat offsets through the
/// input strategy, and hands the provider finished answers. Frame rate never
/// reaches the rules: a timestamp is compared with a beat, and frames only
/// decide when a phase ends. Call [tick] every frame.
class FightController {
  FightController({
    required this.fight,
    required this.input,
    required this.nowMs,
    this.haptics,
    this.audio,
    this.autoCounter = false,
    this.restMs = GameTuning.interExchangeMs,
  });

  final FightProvider fight;
  final InputStrategy input;

  /// A monotonic clock in milliseconds. Real play uses a Stopwatch; tests use a fake.
  final double Function() nowMs;
  final HapticsPort? haptics;
  final AudioPort? audio;

  /// The one-tap game: when an answer opens a counter, the counter is thrown
  /// at once and perfectly (a combo after a perfect answer, else a strike).
  final bool autoCounter;

  /// The pause between exchanges.
  final double restMs;

  double _leadStart = 0;
  int _filler = 0;
  double _lastTapEnd = 0;
  bool _tapUsed = false;
  ResponseEvent? _autoPlan;
  bool _autoSent = false;

  final StreamController<FightEvent> _events = StreamController<FightEvent>.broadcast(sync: true);
  Stream<FightEvent> get events => _events.stream;

  /// The phase, as a notifier so the HUD can show or hide the tell when it changes.
  final ValueNotifier<ControllerPhase> phaseNotifier = ValueNotifier<ControllerPhase>(ControllerPhase.idle);

  /// The tell's progress each frame (0 outside a tell), for the HUD's countdown ring.
  final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0);

  ControllerPhase get phase => phaseNotifier.value;
  ControllerPhase get _phase => phaseNotifier.value;
  set _phase(ControllerPhase p) => phaseNotifier.value = p;

  double _until = 0;
  double _telegraphStart = 0;
  double _beat = 0;
  double _telegraphMs = 0;
  double _openingBeat = 0;
  ResponseEvent? _response;
  OpeningEvent? _opening;
  bool _openingLost = false;
  bool _wasUserPause = false;

  /// 0 when a tell begins, 1 when it lands. The HUD reads this each frame.
  double get telegraphProgress {
    if (_phase != ControllerPhase.waitingResponse || _telegraphMs <= 0) {
      return 0;
    }
    return ((nowMs() - _telegraphStart) / _telegraphMs).clamp(0.0, 1.0);
  }

  /// The move being telegraphed, or null.
  MoveDef? get currentMove => fight.value?.move;

  final List<FightEvent> _queue = <FightEvent>[];
  bool _emitting = false;

  /// Events are delivered in order. A listener may call back into the
  /// controller (for example to resume from a pause); any event that causes
  /// is queued and delivered after the current one.
  void _emit(FightEvent e) {
    _queue.add(e);
    if (_emitting) {
      return;
    }
    _emitting = true;
    try {
      while (_queue.isNotEmpty) {
        final FightEvent next = _queue.removeAt(0);
        if (!_events.isClosed) {
          _events.add(next);
        }
      }
    } finally {
      _emitting = false;
    }
  }

  void _haptic(HapticKind k) {
    final HapticsPort? h = haptics;
    if (h != null) {
      unawaited(h.play(k));
    }
  }

  void _sound(String id) {
    final AudioPort? a = audio;
    if (a != null) {
      unawaited(a.play(id));
    }
  }

  /// Starts the bout's first exchange after a short lead. Call after `fight.start`.
  void begin() {
    final AudioPort? a = audio;
    if (a != null) {
      unawaited(a.preload(GameTuning.allSounds));
      unawaited(a.play(GameTuning.soundBell));
    }
    _lastTapEnd = nowMs() - (GameTuning.tapEveryMs - GameTuning.firstTapAfterMs);
    _enterLead(GameTuning.resumeLeadMs);
  }

  void _enterLead(double ms) {
    _phase = ControllerPhase.lead;
    _leadStart = nowMs();
    _filler = 0;
    _until = _leadStart + ms;
  }

  /// Advances the phases by the clock. Safe to call every frame.
  void tick() {
    final double now = nowMs();
    final double p = telegraphProgress;
    if (progressNotifier.value != p) {
      progressNotifier.value = p;
    }
    switch (_phase) {
      case ControllerPhase.idle:
      case ControllerPhase.paused:
        return;
      case ControllerPhase.lead:
        _fillers(now);
        if (now >= _until) {
          _startTelegraph(now);
        }
      case ControllerPhase.tapMoment:
        if (now >= _until) {
          _lastTapEnd = now;
          _emit(const TapMomentEnded());
          _enterLead(GameTuning.afterTapLeadMs);
        }
      case ControllerPhase.waitingResponse:
        final ResponseEvent? plan = _autoPlan;
        if (plan != null && !_autoSent && now >= _beat - GameTuning.autoAnswerLeadMs) {
          _autoSent = true;
          _onResponse(plan);
        }
        if (now >= _beat + GameTuning.responseCloseMs) {
          _closeResponse(now);
        }
      case ControllerPhase.settling:
        if (now >= _beat) {
          _resolve(now);
        }
      case ControllerPhase.opening:
        if (now >= _openingBeat + GameTuning.openingCloseMs) {
          _closeOpening(now);
        }
      case ControllerPhase.resolving:
        if (now >= _until) {
          _afterResolved(now);
        }
    }
  }

  void _startTelegraph(double now) {
    final FightView? v = fight.value;
    final MoveDef? move = v?.move;
    final int? ms = fight.telegraphMs;
    if (v == null || move == null || ms == null || v.finished) {
      _pause(v != null && v.finished ? PauseReason.finished : PauseReason.corner);
      return;
    }
    _telegraphMs = ms.toDouble();
    _telegraphStart = now;
    _beat = now + _telegraphMs;
    _response = null;
    _opening = null;
    _openingLost = false;
    input.beginResponse(_beat);
    _autoSent = false;
    _autoPlan = autoCounter ? _planAuto(v, move) : null;
    _phase = ControllerPhase.waitingResponse;
    _haptic(HapticKind.tellPulse);
    _sound(GameTuning.tellSound(move.kind));
    _emit(TelegraphStarted(move, _telegraphMs));
  }

  /// Feed every touch here with its timestamp on the same clock as [nowMs].
  void gesture(RawGesture g) {
    switch (_phase) {
      case ControllerPhase.waitingResponse:
        if (autoCounter) {
          return;
        }
        final ResponseEvent? r = input.onResponseGesture(g);
        if (r != null) {
          _onResponse(r);
        }
      case ControllerPhase.opening:
        final OpeningEvent? o = input.onOpeningGesture(g);
        if (o != null) {
          _opening = o;
        }
      case ControllerPhase.tapMoment:
        _powerPunch();
      case ControllerPhase.lead:
      case ControllerPhase.idle:
      case ControllerPhase.settling:
      case ControllerPhase.resolving:
      case ControllerPhase.paused:
        return;
    }
  }

  /// Between exchanges both boxers trade jabs on their own: yours lands a
  /// little, the opponent's is blocked.
  void _fillers(double now) {
    if (!autoCounter) {
      return;
    }
    final double t = now - _leadStart;
    if (_filler == 0 && t >= GameTuning.fillerAtMs[0]) {
      _filler = 1;
      _playerJab(GameTuning.fillerDamage);
    } else if (_filler == 1 && t >= GameTuning.fillerAtMs[1]) {
      _filler = 2;
      _emit(const OpponentJabbed());
      _sound(GameTuning.soundGuard);
    } else if (_filler == 2 && t >= GameTuning.fillerAtMs[2]) {
      _filler = 3;
      _playerJab(GameTuning.fillerDamage);
    }
  }

  void _playerJab(int damage) {
    fight.punch(damage);
    _haptic(HapticKind.selection);
    final AudioPort? a = audio;
    if (a != null) {
      unawaited(a.play(GameTuning.soundHit, volume: 0.5));
    }
    _emit(const PlayerPunched());
  }

  /// The tap in the TAP moment: a Power Punch.
  void _powerPunch() {
    if (_tapUsed) {
      return;
    }
    _tapUsed = true;
    fight.punch(GameTuning.powerPunchDamage);
    _haptic(HapticKind.perfect);
    _sound(GameTuning.soundHit);
    _sound(GameTuning.soundPerfect);
    _until = nowMs() + GameTuning.tapCelebrateMs;
    _emit(const PowerPunched());
  }

  void _startTapMoment(double now) {
    _tapUsed = false;
    _phase = ControllerPhase.tapMoment;
    _until = now + GameTuning.tapWindowMs;
    _sound(GameTuning.soundTapVoice);
    _haptic(HapticKind.tellPulse);
    _emit(const TapMomentStarted());
  }

  /// Chooses how the boxer answers this move. Early opponents are answered
  /// well; later ones sometimes catch him. The same bout always plays the same.
  ResponseEvent? _planAuto(FightView v, MoveDef move) {
    if (move.kind == MoveKind.fake) {
      return null;
    }
    final SeededRng rng = SeededRng(v.config.seed ^ (v.history.length * 7919 + 13));
    final int tier = v.struggle.tier.clamp(1, 4);
    final double missP = GameTuning.autoMissBase + GameTuning.autoMissPerTier * (tier - 1);
    final double perfectP = GameTuning.autoPerfectBase - GameTuning.autoPerfectPerTier * (tier - 1);
    final double roll = rng.nextDouble();
    if (roll < missP) {
      return null;
    }
    final Quality want = roll < missP + perfectP ? Quality.perfect : Quality.good;
    final Response resp = move.kind == MoveKind.flurry || move.kind == MoveKind.ping ? Response.slip : Response.guard;
    for (final double ms in GameTuning.autoOffsetsMs) {
      final BeatOffset o = BeatOffset(ms);
      if (fight.preview(response: resp, offset: o)?.quality == want) {
        return ResponseEvent(resp, o);
      }
    }
    return ResponseEvent(resp, const BeatOffset(0));
  }

  void _onResponse(ResponseEvent r) {
    _response = r;
    final ExchangeOutcome? preview = fight.preview(response: r.response, offset: r.offset);
    final Quality q = preview?.quality ?? Quality.miss;
    final bool opens = (preview?.opening ?? false) && !_openingLost;
    _emit(ResponseRegistered(r.response, q, opens));
    _sound(r.response == Response.slip ? GameTuning.soundSlip : GameTuning.soundGuard);
    _haptic(q == Quality.perfect ? HapticKind.perfect : (q == Quality.miss ? HapticKind.error : HapticKind.selection));
    if (q == Quality.perfect) {
      _sound(GameTuning.soundPerfect);
    }
    // The input strategy has taken its answer; close the response now.
    input.finishResponse();
    final double now = nowMs();
    if (opens && autoCounter) {
      _opening = OpeningEvent(q == Quality.perfect ? OpeningAction.combo : OpeningAction.strike, const BeatOffset(0));
      _emit(const OpeningOpened());
      _phase = ControllerPhase.settling;
    } else if (opens) {
      final double at = (now > _beat ? now : _beat);
      _openingBeat = at + GameTuning.openingDelayMs;
      input.beginOpening(_openingBeat);
      _phase = ControllerPhase.opening;
      _emit(const OpeningOpened());
    } else {
      _phase = ControllerPhase.settling;
    }
  }

  void _closeResponse(double now) {
    final ResponseEvent? r = input.finishResponse();
    _response ??= r;
    if (_response == null) {
      _resolve(now);
    } else {
      _phase = ControllerPhase.settling;
    }
  }

  void _closeOpening(double now) {
    _opening = input.finishOpening() ?? _opening;
    _resolve(now);
  }

  void _resolve(double now) {
    final ResponseEvent? r = _response;
    final OpeningEvent? o = _openingLost ? null : _opening;
    final ExchangeRecord? record = fight.respond(
      response: r?.response ?? Response.takeIt,
      offset: r?.offset ?? const BeatOffset(0),
      counter: o?.action ?? OpeningAction.none,
      strikeOffset: o?.strikeOffset,
    );
    _response = null;
    _opening = null;
    if (record == null) {
      _pause(PauseReason.finished);
      return;
    }
    if (record.outcome.damageTaken > 0) {
      _haptic(HapticKind.hit);
      _sound(GameTuning.soundHit);
    } else if (record.counter != OpeningAction.none && record.outcome.damageDealt > 0) {
      _haptic(HapticKind.hit);
      _sound(record.counter == OpeningAction.combo ? GameTuning.soundPerfect : GameTuning.soundHit);
    }
    _phase = ControllerPhase.resolving;
    _until = now + GameTuning.resolveShowMs;
    _emit(ExchangeResolved(record));
  }

  void _afterResolved(double now) {
    final FightView? v = fight.value;
    if (v == null) {
      _phase = ControllerPhase.idle;
      return;
    }
    if (v.finished) {
      _sound(v.won ? GameTuning.soundDefeat : GameTuning.soundDown);
      _pause(PauseReason.finished);
    } else if (v.state.phase == FightPhase.tenCount) {
      _sound(GameTuning.soundDown);
      _pause(PauseReason.tenCount);
    } else if (v.state.phase == FightPhase.corner) {
      _pause(PauseReason.corner);
    } else {
      if (autoCounter && now - _lastTapEnd >= GameTuning.tapEveryMs) {
        _startTapMoment(now);
      } else {
        _enterLead(restMs);
      }
    }
  }

  void _pause(PauseReason reason) {
    _phase = ControllerPhase.paused;
    _wasUserPause = reason == PauseReason.user;
    _emit(FightPaused(reason));
  }

  /// A player pause. An exchange in progress is dropped without penalty and its
  /// tell restarts on [resume].
  void pause() {
    if (_phase == ControllerPhase.idle || _phase == ControllerPhase.paused) {
      return;
    }
    if (_phase == ControllerPhase.waitingResponse || _phase == ControllerPhase.opening || _phase == ControllerPhase.settling) {
      input.finishResponse();
      input.finishOpening();
      _response = null;
      _opening = null;
    }
    _pause(PauseReason.user);
  }

  /// Continues after a pause, the corner or the ten-count. Does nothing once the bout is over.
  void resume() {
    if (_phase != ControllerPhase.paused) {
      return;
    }
    final FightView? v = fight.value;
    if (v == null || v.finished) {
      return;
    }
    _wasUserPause = false;
    _emit(const FightResumed());
    _enterLead(GameTuning.resumeLeadMs);
  }

  bool get pausedByUser => _phase == ControllerPhase.paused && _wasUserPause;

  /// A Breath: Stamina back to full. Using it in an exchange costs that exchange's opening.
  void breathe() {
    final FightView? v = fight.value;
    if (v == null || v.finished || _phase == ControllerPhase.paused) {
      return;
    }
    if (v.state.player.breathCharges <= 0) {
      return;
    }
    fight.breathe();
    if (_phase == ControllerPhase.waitingResponse || _phase == ControllerPhase.settling) {
      _openingLost = true;
    } else if (_phase == ControllerPhase.opening) {
      _openingLost = true;
      input.finishOpening();
      _opening = null;
      _resolve(nowMs());
    }
  }

  /// A real clock for play: milliseconds since this call.
  static double Function() stopwatchClock() {
    final Stopwatch sw = Stopwatch()..start();
    return () => sw.elapsedMicroseconds / 1000.0;
  }

  Future<void> dispose() {
    phaseNotifier.dispose();
    progressNotifier.dispose();
    return _events.close();
  }
}
