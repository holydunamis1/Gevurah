import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/input/one_tap_strategy.dart';
import 'package:gevurah/core/models/fight_config.dart';
import 'package:gevurah/core/models/stance.dart';
import 'package:gevurah/game/fight_controller.dart';
import 'package:gevurah/game/tuning.dart';

import '../fakes/fakes.dart';
import '../screens/screens_test.dart' show Rigging, makeApp;

class _Clock {
  double now = 0;
  double read() => now;
}

/// Plays a whole tap bout against [id] and returns every sound it made.
Future<List<String>> _sounds(String id, {required bool play, bool superToo = true}) async {
  final Rigging r = await makeApp();
  r.app.fight.start(FightConfig(
    mode: FightMode.journey,
    struggleId: id,
    cardIds: const <String>[],
    stance: Stance.steady,
    seed: 11,
    timingAssist: true,
    easy: true,
  ));
  final _Clock clock = _Clock();
  final FakeAudio audio = FakeAudio();
  final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs, audio: audio);
  c.events.listen((FightEvent e) {
    if (e is FightPaused) {
      if (e.reason == PauseReason.corner) {
        r.app.fight.endCorner();
        c.resume();
      } else if (e.reason == PauseReason.tenCount) {
        r.app.fight.rise(3);
        c.resume();
      }
    }
  });
  c.begin();
  double nextTap = 0;
  double releaseAt = -1;
  bool left = true;
  for (int i = 0; i < 600000; i++) {
    clock.now += 8;
    c.tick();
    if (play && clock.now >= nextTap) {
      nextTap = clock.now + 333;
      c.tapPunch(left: left = !left);
      if (superToo && c.powerNotifier.value >= GameTuning.powerMax) {
        c.superPunch();
      }
    }
    if (play && c.phase == ControllerPhase.waitingResponse && c.telegraphProgress >= 0.97 && releaseAt < 0) {
      c.blockDown();
      releaseAt = clock.now + 200;
    }
    if (releaseAt > 0 && clock.now >= releaseAt) {
      c.blockUp();
      releaseAt = -1;
    }
    if (r.app.fight.value!.finished && c.phase == ControllerPhase.paused) {
      break;
    }
  }
  expect(audio.preloaded, containsAll(GameTuning.allSounds), reason: 'the bell preloads every sound');
  await c.dispose();
  return audio.played;
}

void main() {
  final String tier3 = StruggleCatalog.career.firstWhere((s) => s.tier == 3).id;
  final String tier4 = StruggleCatalog.career.firstWhere((s) => s.tier == 4).id;

  test('a fight that is won makes every sound of a fight: bell, tell, punch, guard, super, guard up, crowd, defeat', () async {
    final Set<String> heard = (await _sounds(tier3, play: true)).toSet();
    for (final String id in <String>[
      GameTuning.soundBell,
      GameTuning.soundTell,
      GameTuning.soundPunch,
      GameTuning.soundGuard,
      GameTuning.soundSuper,
      GameTuning.soundGuardUp,
      GameTuning.soundCrowd,
      GameTuning.soundDefeat,
    ]) {
      expect(heard, contains(id), reason: 'no "$id" in a won fight; heard $heard');
    }
  });

  test('a fight that is lost makes the hit-taken and the knockdown sounds', () async {
    final Set<String> heard = (await _sounds(tier4, play: false)).toSet();
    for (final String id in <String>[GameTuning.soundBell, GameTuning.soundTell, GameTuning.soundHitTaken, GameTuning.soundDown]) {
      expect(heard, contains(id), reason: 'no "$id" in a lost fight; heard $heard');
    }
  });

  test('every sound a fight can make is a bundled, preloaded one', () async {
    final List<String> heard = await _sounds(tier3, play: true);
    expect(<String>{...GameTuning.allSounds, ...GameTuning.lateSounds}.containsAll(heard), isTrue, reason: 'unknown sound in $heard');
  });
}
