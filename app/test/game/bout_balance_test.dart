import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/input/one_tap_strategy.dart';
import 'package:gevurah/core/models/fight_config.dart';
import 'package:gevurah/core/models/struggle_def.dart';
import 'package:gevurah/core/models/stance.dart';
import 'package:gevurah/game/fight_controller.dart';
import 'package:gevurah/game/tuning.dart';

import '../screens/screens_test.dart' show Rigging, makeApp;

class _Clock {
  double now = 0;
  double read() => now;
}

/// A simulated player. [tapsPerSecond] 0 never taps; [blockShare] is the share
/// of the opponent's moves he blocks, and he blocks right at the beat.
class _Bot {
  const _Bot(this.name, {required this.tapsPerSecond, required this.blockShare});

  final String name;
  final double tapsPerSecond;
  final double blockShare;
}

class _Result {
  const _Result({required this.won, required this.seconds, required this.rounds, required this.exchanges, required this.resolve, required this.weightLeft, required this.downs});

  final bool won;
  final double seconds;
  final int rounds;
  final int exchanges;
  final int resolve;
  final int weightLeft;
  final int downs;
}

Future<_Result> _play(StruggleDef s, _Bot bot, {bool boss = false}) async {
  final Rigging r = await makeApp();
  r.app.fight.start(FightConfig(
    mode: FightMode.journey,
    struggleId: s.id,
    cardIds: const <String>[],
    stance: Stance.steady,
    seed: 11,
    timingAssist: true,
    easy: true,
    boss: boss,
  ));
  final _Clock clock = _Clock();
  final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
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
  int moveNo = 0;
  bool blockThis = false;
  bool seenTell = false;
  for (int i = 0; i < 600000; i++) {
    clock.now += 8;
    c.tick();
    if (bot.tapsPerSecond > 0 && clock.now >= nextTap) {
      nextTap = clock.now + 1000 / bot.tapsPerSecond;
      c.tapPunch(left: left = !left);
      if (c.powerNotifier.value >= GameTuning.powerMax) {
        c.superPunch();
      }
    }
    if (c.phase == ControllerPhase.waitingResponse) {
      if (!seenTell) {
        seenTell = true;
        moveNo++;
        // A deterministic share of the moves is blocked.
        blockThis = (moveNo * bot.blockShare).floor() > ((moveNo - 1) * bot.blockShare).floor();
      }
      if (blockThis && c.telegraphProgress >= 0.97 && releaseAt < 0) {
        c.blockDown();
        releaseAt = clock.now + 200;
      }
    } else {
      seenTell = false;
    }
    if (releaseAt > 0 && clock.now >= releaseAt) {
      c.blockUp();
      releaseAt = -1;
    }
    if (r.app.fight.value!.finished && c.phase == ControllerPhase.paused) {
      break;
    }
  }
  final v = r.app.fight.value!;
  final _Result out = _Result(
    won: v.won,
    seconds: clock.now / 1000,
    rounds: v.state.round,
    exchanges: v.history.length,
    resolve: v.state.player.resolve,
    weightLeft: v.state.weight,
    downs: v.state.player.downs,
  );
  await c.dispose();
  return out;
}

void main() {
  const _Bot skilled = _Bot('skilled', tapsPerSecond: 3, blockShare: 1);
  const _Bot casual = _Bot('casual', tapsPerSecond: 2, blockShare: 0.5);
  const _Bot tapOnly = _Bot('tapOnly', tapsPerSecond: 3, blockShare: 0);
  const _Bot idle = _Bot('idle', tapsPerSecond: 0, blockShare: 0);

  test('a boss at level 1 is still beatable by a skilled player, and harder than the plain bout', () async {
    final StringBuffer table = StringBuffer();
    for (final StruggleDef s in StruggleCatalog.career.where((StruggleDef s) => s.tier >= 3)) {
      final _Result plain = await _play(s, skilled);
      final _Result boss = await _play(s, skilled, boss: true);
      table.writeln('${s.id}: plain res${plain.resolve} ${plain.seconds.round()}s  boss ${boss.won ? "W" : "L"} res${boss.resolve} ${boss.seconds.round()}s');
      expect(boss.won, isTrue, reason: '${s.id}: a skilled player must beat the boss\n$table');
      expect(boss.resolve, lessThanOrEqualTo(plain.resolve), reason: s.id);
    }
    // ignore: avoid_print
    print(table);
  });

  test('every one of the 26 opponents: who wins, and how long the bout lasts', () async {
    final StringBuffer table = StringBuffer();
    final List<String> problems = <String>[];
    int tier4Casual = 0;
    for (final StruggleDef s in StruggleCatalog.all) {
      final Map<String, _Result> byBot = <String, _Result>{};
      for (final _Bot b in <_Bot>[skilled, casual, tapOnly, idle]) {
        byBot[b.name] = await _play(s, b);
      }
      table.writeln('${s.id} t${s.tier}: '
          '${byBot.entries.map((MapEntry<String, _Result> e) => '${e.key}=${e.value.won ? "W" : "L"}${e.value.seconds.round()}s/r${e.value.rounds}/res${e.value.resolve}/d${e.value.downs}/x${e.value.exchanges}/w${e.value.weightLeft}').join('  ')}');
      if (byBot['idle']!.won) {
        problems.add('${s.id}: doing nothing wins');
      }
      if (!byBot['skilled']!.won) {
        problems.add('${s.id}: a skilled player loses');
      }
      final double sec = byBot['skilled']!.seconds;
      if (sec < 60 || sec > 280) {
        problems.add('${s.id}: skilled bout lasts ${sec.round()} s');
      }
      if (s.tier == 1 && !byBot['tapOnly']!.won) {
        problems.add('${s.id}: tapping alone should win the first tier');
      }
      if (s.tier == 4 && byBot['tapOnly']!.won) {
        problems.add('${s.id}: tapping alone should not win the last tier');
      }
      if (s.tier == 4 && byBot['casual']!.won) {
        tier4Casual++;
      }
      if (byBot['skilled']!.resolve < 30) {
        problems.add('${s.id}: a skilled player ends with only ${byBot['skilled']!.resolve} Resolve');
      }
      if (s.tier <= 2 && !byBot['casual']!.won) {
        problems.add('${s.id}: a casual player (tap and block half) should win tiers 1-2');
      }
    }
    if (tier4Casual < 3) {
      problems.add('a casual player wins only $tier4Casual of 4 last-tier bouts');
    }
    expect(problems, isEmpty, reason: '\n$table');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
