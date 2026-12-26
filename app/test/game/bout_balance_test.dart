import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/logic/fight_rules.dart';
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
  const _Bot(this.name, {required this.tapsPerSecond, required this.blockShare, this.blockAt = 0.97, this.holdMs = 200, this.uppercut = false});

  /// How far into the tell he presses BLOCK (0.97 is right on the beat), and for how long.
  final double blockAt;
  final double holdMs;

  /// Throws an uppercut whenever the power bar allows one.
  final bool uppercut;

  final String name;
  final double tapsPerSecond;
  final double blockShare;
}

class _Result {
  const _Result({required this.race, required this.rounds2, required this.won, required this.seconds, required this.rounds, required this.exchanges, required this.resolve, required this.weightLeft, required this.downs});

  /// The Resolve at the end of each round, e.g. '82/61/40'.
  final String rounds2;

  /// 'you-foe' every five seconds of the first round: the score race as it is on screen.
  final String race;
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
  int lastRound = 1;
  final List<int> perRound = <int>[];
  final List<String> raceLog = <String>[];
  int nextRace = 5000;
  for (int i = 0; i < 600000; i++) {
    clock.now += 8;
    c.tick();
    if (bot.tapsPerSecond > 0 && clock.now >= nextTap) {
      nextTap = clock.now + 1000 / bot.tapsPerSecond;
      c.tapPunch(left: left = !left);
      if (c.powerNotifier.value >= GameTuning.powerMax) {
        c.superPunch();
      } else if (bot.uppercut && c.powerNotifier.value >= GameTuning.uppercutPowerCost) {
        c.uppercut();
      }
    }
    if (c.phase == ControllerPhase.waitingResponse) {
      if (!seenTell) {
        seenTell = true;
        moveNo++;
        // A deterministic share of the moves is blocked.
        blockThis = (moveNo * bot.blockShare).floor() > ((moveNo - 1) * bot.blockShare).floor();
      }
      if (blockThis && c.telegraphProgress >= bot.blockAt && releaseAt < 0) {
        c.blockDown();
        releaseAt = clock.now + bot.holdMs;
      }
    } else {
      seenTell = false;
    }
    if (releaseAt > 0 && clock.now >= releaseAt) {
      c.blockUp();
      releaseAt = -1;
    }
    if (clock.now >= nextRace && nextRace <= 45000) {
      final st = r.app.fight.value!.state;
      raceLog.add('${FightRules.playerPoints(st.startingWeight, st.weight)}-${FightRules.struggleStrength(st.player)}');
      nextRace += 5000;
    }
    final int round = r.app.fight.value!.state.round;
    if (round != lastRound) {
      perRound.add(r.app.fight.value!.state.player.resolve);
      lastRound = round;
    }
    if (r.app.fight.value!.finished && c.phase == ControllerPhase.paused) {
      break;
    }
  }
  final v = r.app.fight.value!;
  perRound.add(v.state.player.resolve);
  final _Result out = _Result(
    rounds2: perRound.join('/'),
    race: raceLog.join(' '),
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
  // A player who blocks early in the tell (never on the beat), taps steadily and throws an uppercut
  // when the bar allows: the way a person plays. Printed for every opponent, plain and as the boss.
  test('every opponent against a steady player who blocks early and uppercuts (report)', () async {
    const _Bot steady = _Bot('steady', tapsPerSecond: 3, blockShare: 1, blockAt: 0.3, holdMs: 500, uppercut: true);
    const _Bot sloppy = _Bot('sloppy', tapsPerSecond: 3, blockShare: 0.7, blockAt: 0.4, holdMs: 400, uppercut: true);
    final StringBuffer table = StringBuffer();
    for (final StruggleDef s in StruggleCatalog.all) {
      final List<String> cells = <String>[];
      for (final _Bot b in <_Bot>[steady, sloppy]) {
        for (final bool boss in <bool>[false, true]) {
          final _Result r = await _play(s, b, boss: boss);
          cells.add('${b.name}${boss ? "+boss" : ""}=${r.won ? "W" : "L"}${r.seconds.round()}s[${r.rounds2}]d${r.downs}');
        }
      }
      final _Result first = await _play(s, steady, boss: true);
      table.writeln('RACE ${s.id} t${s.tier} (you-foe each 5 s, steady+boss): ${first.race}');
      table.writeln('REPORT ${s.id} t${s.tier} ${s.moves.map((m) => '${m.damage}x${m.hits}').join(",")}: ${cells.join("  ")}');
    }
    // ignore: avoid_print
    print(table);
  }, timeout: const Timeout(Duration(minutes: 12)));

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
      if (s.tier == 4 && s.id != 'giving_up' && byBot['tapOnly']!.won && byBot['tapOnly']!.resolve > 40) {
        problems.add('${s.id}: tapping alone should not win the last tier comfortably (ends with ${byBot['tapOnly']!.resolve} Resolve)');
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
