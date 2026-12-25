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

/// The player tapped: a punch from the left or the right hand.
class PlayerPunched extends FightEvent {
  const PlayerPunched({this.left = true, this.blocked = false});

  final bool left;

  /// The opponent had his guard up: the punch did little.
  final bool blocked;
}

/// The opponent raised his guard (tier 3 and 4) for [ms].
class GuardRaised extends FightEvent {
  const GuardRaised(this.ms);

  final double ms;
}

class GuardDropped extends FightEvent {
  const GuardDropped();
}

/// The rewarded Second wind got the player back up at once after a knockdown.
class SecondWindUsed extends FightEvent {
  const SecondWindUsed();
}

/// The player threw the SUPER punch from a full power meter.
class PowerPunched extends FightEvent {
  const PowerPunched();
}

/// The player threw the uppercut (swipe up or its button).
class PlayerUppercut extends FightEvent {
  const PlayerUppercut({required this.throughGuard});

  /// The opponent had his guard up: the punch went through it.
  final bool throughGuard;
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

enum ControllerPhase { idle, lead, waitingResponse, opening, settling, resolving, paused }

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

  /// The tap game: the player's taps are punches, one BLOCK button answers the
  /// opponent's moves, and when a block opens a counter it is thrown at once
  /// (a combo after a perfect block, else a strike).
  final bool autoCounter;

  /// The pause between exchanges.
  final double restMs;

  /// The rewarded Second wind: the first knockdown is not a ten-count; the
  /// player gets straight back up with some Resolve.
  bool secondWind = false;
  bool _windUsed = false;
  double _guardUntil = 0;

  /// True while the opponent holds his guard up.
  bool get guardUp => _guardUntil > 0 && nowMs() < _guardUntil;

  double _uppercutRecoverUntil = 0;

  /// True while the player is recovering from an uppercut: taps do nothing.
  bool get recovering => _uppercutRecoverUntil > 0 && nowMs() < _uppercutRecoverUntil;

  /// How many uppercuts have been thrown in this bout.
  int uppercutsThrown = 0;

  bool _answered = false;
  bool _blockHeld = false;
  double _blockSince = 0;
  double _lastTapSound = -1000;

  /// The power meter, 0 to [GameTuning.powerMax], for the SUPER button.
  /// Test builds only (dart-define START_POWER): start the bout with some power, so the uppercut and SUPER can be tried on an emulator at once.
  final ValueNotifier<double> powerNotifier = ValueNotifier<double>(const int.fromEnvironment('START_POWER').toDouble());

  /// True while the BLOCK button is held.
  final ValueNotifier<bool> blockNotifier = ValueNotifier<bool>(false);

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

  final List<({double at, String id, double volume})> _pendingSounds = <({double at, String id, double volume})>[];

  /// Plays [id] after [ms] of the controller's own clock (so tests that drive a fake
  /// clock see it too), so an impact sound lands with the glove in view and not at the
  /// instant the tap or the hit is decided.
  void _soundAfter(String id, double ms, {double volume = 1.0}) {
    if (audio == null) {
      return;
    }
    _pendingSounds.add((at: nowMs() + ms, id: id, volume: volume));
  }

  void _playDueSounds() {
    if (_pendingSounds.isEmpty) {
      return;
    }
    final double now = nowMs();
    final AudioPort? a = audio;
    _pendingSounds.removeWhere((({double at, String id, double volume}) p) {
      if (p.at > now) {
        return false;
      }
      if (a != null) {
        unawaited(a.play(p.id, volume: p.volume));
      }
      return true;
    });
  }

  /// Starts the bout's first exchange after a short lead. Call after `fight.start`.
  void begin() {
    final AudioPort? a = audio;
    if (a != null) {
      unawaited(a.preload(GameTuning.allSounds));
      unawaited(a.play(GameTuning.soundBell));
      unawaited(a.play(GameTuning.refFight));
    }
    _enterLead(GameTuning.resumeLeadMs);
  }

  void _enterLead(double ms) {
    _phase = ControllerPhase.lead;
    _until = nowMs() + ms;
  }

  /// Advances the phases by the clock. Safe to call every frame.
  void tick() {
    final double now = nowMs();
    _playDueSounds();
    if (_guardUntil > 0 && now >= _guardUntil) {
      _guardUntil = 0;
      _emit(const GuardDropped());
    }
    final double p = telegraphProgress;
    if (progressNotifier.value != p) {
      progressNotifier.value = p;
    }
    switch (_phase) {
      case ControllerPhase.idle:
      case ControllerPhase.paused:
        return;
      case ControllerPhase.lead:
        if (now >= _until) {
          _startTelegraph(now);
        }
      case ControllerPhase.waitingResponse:
        if (autoCounter && _blockHeld && !_answered && now - _blockSince <= GameTuning.heldBlockMaxMs && now >= _beat - GameTuning.heldBlockLeadMs) {
          _answered = true;
          _onResponse(ResponseEvent(Response.guard, _offsetFor(Quality.good)));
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
    _answered = false;
    _phase = ControllerPhase.waitingResponse;
    _haptic(HapticKind.tellPulse);
    _sound(GameTuning.tellSound(move.kind));
    _emit(TelegraphStarted(move, _telegraphMs));
  }

  /// Feed every touch here with its timestamp on the same clock as [nowMs].
  void gesture(RawGesture g) {
    if (autoCounter) {
      return;
    }
    switch (_phase) {
      case ControllerPhase.waitingResponse:
        final ResponseEvent? r = input.onResponseGesture(g);
        if (r != null) {
          _onResponse(r);
        }
      case ControllerPhase.opening:
        final OpeningEvent? o = input.onOpeningGesture(g);
        if (o != null) {
          _opening = o;
        }
      case ControllerPhase.lead:
      case ControllerPhase.idle:
      case ControllerPhase.settling:
      case ControllerPhase.resolving:
      case ControllerPhase.paused:
        return;
    }
  }

  /// The tap game: a tap anywhere on the screen is a punch, from the left hand
  /// on the left half and the right hand on the right half. Taps do nothing
  /// while BLOCK is held, as in a real guard.
  void tapPunch({required bool left}) {
    if (!autoCounter || _blockHeld || recovering || _phase == ControllerPhase.idle || _phase == ControllerPhase.paused) {
      return;
    }
    final FightView? v = fight.value;
    if (v == null || v.finished) {
      return;
    }
    final int tier = v.struggle.tier.clamp(1, GameTuning.tapsToKo.length);
    final bool guarded = guardUp;
    int damage = _atLeastOne((v.state.startingWeight / GameTuning.tapsToKo[tier - 1]).ceil());
    if (guarded) {
      damage = _atLeastOne(damage * GameTuning.guardTapPercent ~/ 100);
    }
    fight.punch(damage);
    _addPower(guarded ? GameTuning.powerPerTap / 3 : GameTuning.powerPerTap);
    _haptic(HapticKind.selection);
    final double now = nowMs();
    if (now - _lastTapSound >= GameTuning.tapSoundGapMs) {
      _lastTapSound = now;
      final AudioPort? a = audio;
      if (a != null) {
        _soundAfter(guarded ? GameTuning.soundGuard : GameTuning.soundPunch, GameTuning.punchImpactMs, volume: guarded ? 0.45 : 0.7);
      }
    }
    _emit(PlayerPunched(left: left, blocked: guarded));
    _afterPunch();
  }

  /// The uppercut: [GameTuning.uppercutTaps] taps' damage, through a raised guard, for
  /// [GameTuning.uppercutPowerCost] of the power meter. Nothing happens (and no recovery
  /// starts) without that much power, while blocking, or while still recovering.
  void uppercut() {
    if (!autoCounter || _blockHeld || recovering || powerNotifier.value < GameTuning.uppercutPowerCost || _phase == ControllerPhase.idle || _phase == ControllerPhase.paused) {
      return;
    }
    final FightView? v = fight.value;
    if (v == null || v.finished) {
      return;
    }
    final int tier = v.struggle.tier.clamp(1, GameTuning.tapsToKo.length);
    final bool guarded = guardUp;
    final int tap = _atLeastOne((v.state.startingWeight / GameTuning.tapsToKo[tier - 1]).ceil());
    powerNotifier.value = powerNotifier.value - GameTuning.uppercutPowerCost;
    _uppercutRecoverUntil = nowMs() + GameTuning.uppercutRecoveryMs;
    uppercutsThrown++;
    fight.punch(tap * GameTuning.uppercutTaps);
    _haptic(HapticKind.hit);
    _soundAfter(GameTuning.soundHit, GameTuning.punchImpactMs, volume: 0.9);
    _emit(PlayerUppercut(throughGuard: guarded));
    _afterPunch();
  }

  /// The SUPER punch, from a full power meter.
  void superPunch() {
    if (!autoCounter || powerNotifier.value < GameTuning.powerMax || _phase == ControllerPhase.idle || _phase == ControllerPhase.paused) {
      return;
    }
    final FightView? v = fight.value;
    if (v == null || v.finished) {
      return;
    }
    powerNotifier.value = 0;
    fight.punch(_atLeastOne((v.state.startingWeight * GameTuning.superPercent / 100).round()));
    _haptic(HapticKind.perfect);
    _sound(GameTuning.soundSuper);
    _sound(GameTuning.soundCrowd);
    _emit(const PowerPunched());
    _afterPunch();
  }

  int _atLeastOne(int n) => n < 1 ? 1 : n;

  void _addPower(double by) {
    final double next = powerNotifier.value + by;
    powerNotifier.value = next > GameTuning.powerMax ? GameTuning.powerMax : next;
  }

  /// The last of the Weight can go to a punch: the bout is over at once.
  void _afterPunch() {
    final FightView? v = fight.value;
    if (v != null && v.finished) {
      input.finishResponse();
      input.finishOpening();
      _response = null;
      _opening = null;
      _sound(GameTuning.soundDefeat);
      _sound(GameTuning.soundCrowd);
      _pause(PauseReason.finished);
    }
  }

  /// The BLOCK button went down. In a tell it answers the move at once: a press
  /// anywhere in the tell is at least a good block, and one near the beat a
  /// perfect block.
  void blockDown() {
    if (!autoCounter || _phase == ControllerPhase.idle || _phase == ControllerPhase.paused) {
      return;
    }
    if (!_blockHeld) {
      _blockSince = nowMs();
    }
    _blockHeld = true;
    blockNotifier.value = true;
    if (_phase == ControllerPhase.waitingResponse && !_answered) {
      _answered = true;
      final BeatOffset exact = BeatOffset(nowMs() - _beat);
      final bool usable = fight.preview(response: Response.guard, offset: exact)?.quality != Quality.miss;
      _onResponse(ResponseEvent(Response.guard, usable ? exact : _offsetFor(Quality.good)));
    }
  }

  void blockUp() {
    _blockHeld = false;
    blockNotifier.value = false;
  }

  /// The first offset that gives a block of quality [want].
  BeatOffset _offsetFor(Quality want) {
    for (final double ms in GameTuning.autoOffsetsMs) {
      final BeatOffset o = BeatOffset(ms);
      if (fight.preview(response: Response.guard, offset: o)?.quality == want) {
        return o;
      }
    }
    return const BeatOffset(0);
  }

  void _onResponse(ResponseEvent r) {
    _response = r;
    final ExchangeOutcome? preview = fight.preview(response: r.response, offset: r.offset);
    final Quality q = preview?.quality ?? Quality.miss;
    // A bait is a trap: the tap game never strikes into one.
    final bool bait = fight.value?.move?.kind == MoveKind.bait;
    final bool opens = (preview?.opening ?? false) && !_openingLost && !(autoCounter && bait);
    _emit(ResponseRegistered(r.response, q, opens));
    _sound(r.response == Response.slip ? GameTuning.soundSlip : GameTuning.soundGuard);
    _haptic(q == Quality.perfect ? HapticKind.perfect : (q == Quality.miss ? HapticKind.error : HapticKind.selection));
    if (q == Quality.perfect) {
      _sound(GameTuning.soundPerfect);
    }
    if (autoCounter && q != Quality.miss) {
      _addPower(q == Quality.perfect ? GameTuning.powerPerfectBlock : GameTuning.powerGoodBlock);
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
      _soundAfter(GameTuning.soundHitTaken, GameTuning.foeImpactMs);
      _soundAfter(GameTuning.soundGrunt, GameTuning.foeImpactMs);
    } else if (record.counter != OpeningAction.none && record.outcome.damageDealt > 0) {
      _haptic(HapticKind.hit);
      _soundAfter(record.counter == OpeningAction.combo ? GameTuning.soundPerfect : GameTuning.nextHitSound(), GameTuning.punchImpactMs);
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
      _sound(GameTuning.refKnockout);
      _sound(v.won ? GameTuning.soundCheer : GameTuning.soundGasp);
      _pause(PauseReason.finished);
    } else if (v.state.phase == FightPhase.tenCount) {
      if (autoCounter && secondWind && !_windUsed) {
        _windUsed = true;
        fight.rise(GameTuning.secondWindTaps);
        _sound(GameTuning.soundPerfect);
        _emit(const SecondWindUsed());
        _enterLead(GameTuning.resumeLeadMs);
        return;
      }
      _sound(GameTuning.soundDown);
      _sound(GameTuning.soundGasp);
      _pause(PauseReason.tenCount);
    } else if (v.state.phase == FightPhase.corner) {
      _pause(PauseReason.corner);
    } else {
      _raiseGuardIfDue(v, now);
      _enterLead(_restFor(v));
    }
  }

  /// Opponents hold their guard up in the rest after every Nth exchange (by tier).
  void _raiseGuardIfDue(FightView v, double now) {
    if (!autoCounter) {
      return;
    }
    final int tier = v.struggle.tier.clamp(1, GameTuning.tapCycleMs.length);
    final int every = GameTuning.guardEvery[tier - 1];
    if (tier < GameTuning.guardFromTier || every <= 0 || v.state.exchangeIndex % every != 0) {
      return;
    }
    _guardUntil = now + GameTuning.guardMs;
    _sound(GameTuning.soundGuardUp);
    _emit(const GuardRaised(GameTuning.guardMs));
  }

  /// The rest before the next attack. In the tap game it shrinks with the
  /// opponent's tier: a stronger opponent attacks more often.
  double _restFor(FightView v) {
    if (!autoCounter) {
      return restMs;
    }
    final int tier = v.struggle.tier.clamp(1, GameTuning.tapCycleMs.length);
    final double tell = (fight.telegraphMs ?? 700).toDouble();
    final double rest = GameTuning.tapCycleMs[tier - 1] * GameTuning.roundPace(v.state.round) - tell - GameTuning.resolveShowMs;
    return rest < GameTuning.minRestMs ? GameTuning.minRestMs : rest;
  }

  void _pause(PauseReason reason) {
    blockUp();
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

  /// Goes on after an Endurance run ended: the provider restores the player and
  /// the controller picks the fight back up.
  bool revive() {
    if (_phase != ControllerPhase.paused || !fight.revive()) {
      return false;
    }
    resume();
    return true;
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
    _pendingSounds.clear();
    phaseNotifier.dispose();
    progressNotifier.dispose();
    powerNotifier.dispose();
    blockNotifier.dispose();
    return _events.close();
  }
}
