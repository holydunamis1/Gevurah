import 'package:gevurah/core/models/beat_offset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/input/input_strategy.dart';
import 'package:gevurah/core/input/one_tap_strategy.dart';
import 'package:gevurah/core/logic/fight_rules.dart';
import 'package:gevurah/core/models/exchange_outcome.dart';
import 'package:gevurah/core/models/exchange_record.dart';
import 'package:gevurah/core/models/fight_config.dart';
import 'package:gevurah/core/models/player_state.dart';
import 'package:gevurah/core/models/stance.dart';
import 'package:gevurah/game/fight_controller.dart';
import 'package:gevurah/game/tuning.dart';
import 'package:gevurah/screens/ten_count_screen.dart';

import '../screens/screens_test.dart' show Rigging, host, makeApp;

class _Clock {
  double now = 0;
  double read() => now;
}

FightConfig easyConfig({int seed = 5}) => FightConfig(
      mode: FightMode.journey,
      struggleId: StruggleCatalog.career.first.id,
      cardIds: const <String>[],
      stance: Stance.steady,
      seed: seed,
      timingAssist: true,
      easy: true,
    );

void main() {
  group('OneTapStrategy', () {
    test('a tap or a swipe near the beat is a block with its offset', () {
      final OneTapStrategy s = OneTapStrategy()..beginResponse(1000);
      expect(s.onResponseGesture(const RawGesture.swipe(1030, dx: 120)), ResponseEvent(Response.guard, const BeatOffset(30)));
      expect(s.onResponseGesture(const RawGesture.tap(1040)), isNull, reason: 'one answer per move');
      expect(s.finishResponse()?.response, Response.guard);
    });

    test('a touch far from the beat is ignored', () {
      final OneTapStrategy s = OneTapStrategy()..beginResponse(1000);
      expect(s.onResponseGesture(const RawGesture.tap(100)), isNull);
      expect(s.finishResponse(), isNull);
    });

    test('there is nothing to do in the opening', () {
      final OneTapStrategy s = OneTapStrategy()..beginOpening(500);
      expect(s.onOpeningGesture(const RawGesture.tap(500)), isNull);
      expect(s.finishOpening(), isNull);
    });
  });

  group('the one-tap game', () {
    test('the easy flag survives a config round trip and is absent otherwise', () {
      expect(FightConfig.fromJson(easyConfig().toJson()), easyConfig());
      expect(easyConfig().copyWith(easy: false).toJson().containsKey('easy'), isFalse);
    });

    test('Stamina is effectively endless', () async {
      final Rigging r = await makeApp();
      r.app.fight.start(easyConfig());
      expect(r.app.fight.value!.state.player.stamina, greaterThan(PlayerState.maxStamina * 100));
    });

    test('the last of the Weight can go to a punch, and that ends the bout', () async {
      final Rigging r = await makeApp();
      r.app.fight.start(easyConfig());
      final int start = r.app.fight.value!.state.weight;
      expect(start, StruggleCatalog.career.first.weight * FightTuning.easyWeightFactor);
      expect(r.app.fight.punch(1), isTrue);
      expect(r.app.fight.value!.state.weight, start - 1);
      expect(r.app.fight.value!.finished, isFalse);
      expect(r.app.fight.punch(100000), isTrue);
      expect(r.app.fight.value!.finished, isTrue);
      expect(r.app.fight.value!.won, isTrue);
      expect(r.app.fight.punch(3), isFalse, reason: 'the bout is over');
    });

    test('the scoreboard: points are the Weight removed against the Resolve lost', () {
      expect(FightRules.playerPoints(200, 150), 25);
      expect(FightRules.playerPoints(200, 0), 100);
      expect(FightRules.playerPoints(0, 0), 0);
      expect(FightRules.struggleStrength(const PlayerState.initial()), 0);
      expect(FightRules.struggleStrength(const PlayerState.initial().copyWith(resolve: 70, downs: 1)), 30 + FightTuning.pointsPerDown);
    });

    test('every tap is a punch from the hand on its side, and none lands while BLOCK is held', () async {
      final Rigging r = await makeApp();
      r.app.fight.start(easyConfig());
      final _Clock clock = _Clock();
      final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
      final List<FightEvent> seen = <FightEvent>[];
      c.events.listen(seen.add);
      c.begin();
      final int start = r.app.fight.value!.state.weight;
      c.tapPunch(left: true);
      c.tapPunch(left: false);
      final List<PlayerPunched> punches = seen.whereType<PlayerPunched>().toList();
      expect(punches.map((PlayerPunched p) => p.left), <bool>[true, false]);
      expect(r.app.fight.value!.state.weight, lessThan(start));
      expect(c.powerNotifier.value, closeTo(GameTuning.powerPerTap * 2, 0.001));
      c.blockDown();
      c.tapPunch(left: true);
      expect(seen.whereType<PlayerPunched>(), hasLength(2), reason: 'BLOCK is held: no punch');
      c.blockUp();
      c.tapPunch(left: true);
      expect(seen.whereType<PlayerPunched>(), hasLength(3));
      await c.dispose();
    });

    test('the uppercut costs power, hits for four taps, and stops punching for a moment', () async {
      final Rigging r = await makeApp();
      r.app.fight.start(easyConfig());
      final _Clock clock = _Clock();
      final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
      final List<FightEvent> seen = <FightEvent>[];
      c.events.listen(seen.add);
      c.begin();
      c.uppercut();
      expect(seen.whereType<PlayerUppercut>(), isEmpty, reason: 'no power yet');
      expect(c.recovering, isFalse, reason: 'a refused uppercut starts no recovery');
      for (int i = 0; i < 120 && c.powerNotifier.value < GameTuning.uppercutPowerCost; i++) {
        c.tapPunch(left: i.isEven);
      }
      final double power = c.powerNotifier.value;
      expect(power, greaterThanOrEqualTo(GameTuning.uppercutPowerCost));
      final int tier = r.app.fight.value!.struggle.tier;
      final int startWeight = r.app.fight.value!.state.startingWeight;
      final int tap = (startWeight / GameTuning.tapsToKo[tier - 1]).ceil();
      final int before = r.app.fight.value!.state.weight;
      c.uppercut();
      expect(seen.whereType<PlayerUppercut>(), hasLength(1));
      expect(c.uppercutsThrown, 1);
      expect(c.powerNotifier.value, closeTo(power - GameTuning.uppercutPowerCost, 0.001));
      expect(before - r.app.fight.value!.state.weight, tap * GameTuning.uppercutTaps);
      expect(c.recovering, isTrue);
      final int punches = seen.whereType<PlayerPunched>().length;
      c.tapPunch(left: true);
      expect(seen.whereType<PlayerPunched>(), hasLength(punches), reason: 'recovering: the tap does nothing');
      clock.now += GameTuning.uppercutRecoveryMs + 1;
      expect(c.recovering, isFalse);
      c.tapPunch(left: true);
      expect(seen.whereType<PlayerPunched>(), hasLength(punches + 1));
      c.blockDown();
      c.uppercut();
      expect(seen.whereType<PlayerUppercut>(), hasLength(1), reason: 'BLOCK is held: no uppercut');
      await c.dispose();
    });

    test('the SUPER punch needs a full power meter, spends it, and hits hard', () async {
      final Rigging r = await makeApp();
      r.app.fight.start(easyConfig());
      final _Clock clock = _Clock();
      final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
      final List<FightEvent> seen = <FightEvent>[];
      c.events.listen(seen.add);
      c.begin();
      c.superPunch();
      expect(seen.whereType<PowerPunched>(), isEmpty, reason: 'the meter is empty');
      for (int i = 0; i < 400 && c.powerNotifier.value < GameTuning.powerMax; i++) {
        c.tapPunch(left: i.isEven);
      }
      expect(c.powerNotifier.value, GameTuning.powerMax);
      final int before = r.app.fight.value!.state.weight;
      c.superPunch();
      expect(seen.whereType<PowerPunched>(), hasLength(1));
      expect(c.powerNotifier.value, 0);
      final int start = r.app.fight.value!.state.startingWeight;
      expect(before - r.app.fight.value!.state.weight, (start * GameTuning.superPercent / 100).round());
      await c.dispose();
    });

    test('BLOCK in a tell is at least a good block; one at the beat is perfect; holding is good', () async {
      Future<(Quality, double)> blockAt({required bool hold}) async {
        final Rigging r = await makeApp();
        r.app.fight.start(easyConfig());
        final _Clock clock = _Clock();
        final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
        Quality? q;
        c.events.listen((FightEvent e) {
          if (e is ResponseRegistered) {
            q = e.quality;
          }
        });
        c.begin();
        if (hold) {
          c.blockDown();
        }
        for (int i = 0; i < 4000 && c.phase != ControllerPhase.waitingResponse; i++) {
          clock.now += 8;
          c.tick();
        }
        expect(c.phase, ControllerPhase.waitingResponse);
        if (!hold) {
          for (int i = 0; i < 4000 && c.phase == ControllerPhase.waitingResponse && c.telegraphProgress < 0.999; i++) {
            clock.now += 8;
            c.tick();
          }
          c.blockDown();
        }
        for (int i = 0; i < 400 && q == null; i++) {
          clock.now += 8;
          c.tick();
        }
        final double power = c.powerNotifier.value;
        await c.dispose();
        return (q ?? Quality.miss, power);
      }

      final (Quality early, double earlyPower) = await blockAt(hold: false);
      expect(early, isNot(Quality.miss), reason: 'a press in the tell always blocks');
      expect(earlyPower, greaterThan(0));
      final (Quality held, _) = await blockAt(hold: true);
      expect(held, Quality.good, reason: 'a held block is good, never perfect');
    });

    test('a bout: taps and blocks win; no taps and no blocks lose', () async {
      Future<String> play({required bool tap, required bool block}) async {
        final Rigging r = await makeApp();
        r.app.fight.start(easyConfig());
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
        for (int i = 0; i < 400000; i++) {
          clock.now += 8;
          c.tick();
          if (tap && clock.now >= nextTap) {
            nextTap = clock.now + 330;
            c.tapPunch(left: left = !left);
            if (c.powerNotifier.value >= GameTuning.powerMax) {
              c.superPunch();
            }
          }
          if (block && c.phase == ControllerPhase.waitingResponse && c.telegraphProgress >= 0.97 && releaseAt < 0) {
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
        final v = r.app.fight.value!;
        expect(v.finished, isTrue, reason: 'tap=$tap block=$block');
        final String how = 'tap=$tap block=$block end=${v.state.end} round=${v.state.round} weight=${v.state.weight}/${v.state.startingWeight} resolve=${v.state.player.resolve} downs=${v.state.player.downs} exchanges=${v.history.length}';
        await c.dispose();
        return v.won ? 'WON $how' : 'LOST $how';
      }

      final String both = await play(tap: true, block: true);
      final String tapOnly = await play(tap: true, block: false);
      final String nothing = await play(tap: false, block: false);
      expect(nothing, startsWith('LOST'), reason: 'both: $both | tap only: $tapOnly | nothing: $nothing');
      expect(both, startsWith('WON'), reason: 'both: $both | tap only: $tapOnly | nothing: $nothing');
      expect(tapOnly, startsWith('WON'), reason: 'both: $both | tap only: $tapOnly | nothing: $nothing');
    });
  });

  testWidgets('the one-tap ten-count has a single button that stands the player up', (WidgetTester t) async {
    final Rigging r = await makeApp();
    final List<int> rose = <int>[];
    await t.pumpWidget(host(r.app, TenCountScreen(simple: true, onRise: rose.add)));
    await t.pump();
    expect(find.text('Tap'), findsNothing);
    await t.tap(find.text('Stand up'));
    expect(rose, <int>[TenCountScreen.targetTaps]);
  });
}
