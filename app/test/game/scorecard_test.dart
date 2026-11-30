import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/input/one_tap_strategy.dart';
import 'package:gevurah/core/models/fight_config.dart';
import 'package:gevurah/core/models/stance.dart';
import 'package:gevurah/game/fight_controller.dart';
import 'package:gevurah/game/tuning.dart';
import 'package:gevurah/providers/fight_provider.dart';
import 'package:gevurah/screens/parts/fight_hints.dart';
import 'package:gevurah/screens/parts/score_card.dart';

import '../screens/screens_test.dart' show Rigging, host, makeApp;

class _Clock {
  double now = 0;
  double read() => now;
}

void main() {
  hintTests();
  test('each round that ends in the corner leaves a card; the bout leaves a final one', () async {
    final Rigging r = await makeApp();
    r.app.fight.start(FightConfig(
      mode: FightMode.journey,
      struggleId: StruggleCatalog.career.first.id,
      cardIds: const <String>[],
      stance: Stance.steady,
      seed: 11,
      timingAssist: true,
      easy: true,
    ));
    final _Clock clock = _Clock();
    final FightController c = FightController(fight: r.app.fight, input: OneTapStrategy(), nowMs: clock.read, autoCounter: true, restMs: GameTuning.easyRestMs);
    int corners = 0;
    c.events.listen((FightEvent e) {
      if (e is FightPaused && e.reason == PauseReason.corner) {
        corners++;
        final RoundCard? now = r.app.fight.currentCard;
        r.app.fight.endCorner();
        expect(r.app.fight.roundCards.last.you, now!.you);
        expect(r.app.fight.roundCards.length, corners);
        c.resume();
      }
    });
    c.begin();
    double nextTap = 0;
    double releaseAt = -1;
    bool left = true;
    for (int i = 0; i < 600000; i++) {
      clock.now += 8;
      c.tick();
      if (clock.now >= nextTap) {
        nextTap = clock.now + 333;
        c.tapPunch(left: left = !left);
      }
      if (c.phase == ControllerPhase.waitingResponse && c.telegraphProgress >= 0.97 && releaseAt < 0) {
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
    expect(corners, greaterThanOrEqualTo(1));
    expect(r.app.fight.currentCard!.you, 100, reason: 'a knockout takes all the Weight');
    final FightFinish? done = await r.app.fight.finish();
    expect(done!.roundCards.length, corners);
    expect(done.finalCard!.you, 100);
    await c.dispose();
  });

  testWidgets('the score card lists each round and the final score', (WidgetTester t) async {
    final Rigging r = await makeApp();
    await t.pumpWidget(host(
      r.app,
      const ScoreCard(
        rows: <RoundCard>[RoundCard(round: 1, you: 40, foe: 12)],
        finalRow: RoundCard(round: 2, you: 100, foe: 20),
        youLabel: 'You',
        foeLabel: 'Foe',
        locale: 'en',
        decision: 'You won on points',
      ),
    ));
    expect(find.text('After round 1'), findsOneWidget);
    expect(find.text('You 40 - Foe 12'), findsOneWidget);
    expect(find.text('Final'), findsOneWidget);
    expect(find.text('You 100 - Foe 20'), findsOneWidget);
    expect(find.text('You won on points'), findsOneWidget);
  });
}

void hintTests() {
  for (final (FightHintKind, String) k in <(FightHintKind, String)>[(FightHintKind.tap, 'TAP HERE'), (FightHintKind.block, 'HOLD BLOCK')]) {
    testWidgets('the ${k.$1.name} hint draws its words and takes no touches', (WidgetTester t) async {
      final Rigging r = await makeApp();
      await t.pumpWidget(host(r.app, FightHint(kind: k.$1, tapLabel: 'TAP HERE', blockLabel: 'HOLD BLOCK')));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      expect(find.text(k.$2), findsOneWidget);
      expect(find.byType(IgnorePointer), findsWidgets);
    });
  }

  testWidgets('no hint draws nothing', (WidgetTester t) async {
    final Rigging r = await makeApp();
    await t.pumpWidget(host(r.app, const FightHint(kind: FightHintKind.none, tapLabel: 'TAP HERE', blockLabel: 'HOLD BLOCK')));
    expect(find.text('TAP HERE'), findsNothing);
    expect(find.text('HOLD BLOCK'), findsNothing);
  });
}
