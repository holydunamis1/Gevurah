// The interruption schedule, one test per row. See the Project doc
// "Interruption Schedule — ads, rating, share, reminder".
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/models/exchange_record.dart';
import 'package:gevurah/core/models/fight_config.dart';
import 'package:gevurah/core/models/fight_state.dart';
import 'package:gevurah/core/models/beat_offset.dart';
import 'package:gevurah/core/models/progress.dart';
import 'package:gevurah/screens/result_screen.dart';

import '../fakes/fakes.dart';
import 'screens_test.dart' show Rigging, host, journeyConfig, makeApp;

final DateTime _old = DateTime(2026, 10, 1);
final String first = StruggleCatalog.career.first.id;

Progress _withWins(int wins) => Progress.initial(starterCardIds: const <String>[]).copyWith(bouts: <String, BoutRecord>{'other': BoutRecord(stars: 3, wins: wins)});

/// Ends a journey bout with a win (one huge punch) or a loss (taking every blow).
Future<void> _showResult(WidgetTester t, Rigging r, {bool win = true, FightConfig? config}) async {
  expect(r.app.fight.start(config ?? journeyConfig(first)), isTrue);
  if (win) {
    r.app.fight.punch(1 << 30);
  } else {
    for (int i = 0; i < 800 && !r.app.fight.value!.finished; i++) {
      final FightPhase phase = r.app.fight.value!.state.phase;
      if (phase == FightPhase.corner) {
        r.app.fight.endCorner();
      } else if (phase == FightPhase.tenCount) {
        r.app.fight.rise(0);
      } else {
        r.app.fight.respond(response: Response.takeIt, offset: const BeatOffset(0));
      }
    }
  }
  await t.pumpWidget(host(r.app, ResultScreen(onContinue: () {}, onTryAgain: () {}, onHome: () {}, onRetry: () {})));
  await t.pump();
  await t.pump();
  await t.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('first session: a win shows no rating prompt, no reminder offer and no notification question', (WidgetTester t) async {
    final FakeReview review = FakeReview();
    final Rigging r = await makeApp(review: review, installedAt: _old, firstSession: true, progress: _withWins(9));
    await _showResult(t, r);
    expect(review.requested, 0);
    expect(find.text('Remind me to play daily?'), findsNothing);
    expect(r.notifications.requests, 0);
  });

  testWidgets('a rating-eligible win asks for the rating and skips the interstitial and the reminder offer', (WidgetTester t) async {
    final FakeReview review = FakeReview();
    final Rigging r = await makeApp(review: review, installedAt: _old, progress: _withWins(9));
    await _showResult(t, r);
    expect(r.app.fight.value!.stars, greaterThanOrEqualTo(2));
    expect(review.requested, 1);
    expect(r.ads.interstitialsShown, 0, reason: 'the rating prompt wins the pause');
    expect(find.text('Remind me to play daily?'), findsNothing);
  });

  testWidgets('a win that is not rating-eligible shows the interstitial, and the reminder offer on the third win only once', (WidgetTester t) async {
    final FakeReview review = FakeReview();
    final Rigging r = await makeApp(review: review, installedAt: _old, progress: _withWins(2));
    await _showResult(t, r);
    expect(review.requested, 0);
    expect(r.ads.interstitialsShown, 1);
    expect(find.text('Remind me to play daily?'), findsOneWidget);
    expect(r.app.settings.settings.reminderOffered, isTrue);
    await t.pumpWidget(const SizedBox());
    final Rigging again = await makeApp(storage: r.storage, review: review, installedAt: _old);
    await _showResult(t, again, config: journeyConfig(first));
    expect(find.text('Remind me to play daily?'), findsNothing, reason: 'the offer is shown once, ever');
  });

  testWidgets('declining the reminder offer asks for no permission', (WidgetTester t) async {
    final Rigging r = await makeApp(review: FakeReview(), installedAt: _old, progress: _withWins(2));
    await _showResult(t, r);
    await t.tap(find.text('No thanks'));
    await t.pump();
    expect(find.text('Remind me to play daily?'), findsNothing);
    expect(r.notifications.requests, 0);
  });

  testWidgets('a win offers Share your win; the button only opens the share sheet', (WidgetTester t) async {
    final FakeShare share = FakeShare();
    final Rigging r = await makeApp(share: share);
    await _showResult(t, r);
    expect(find.text('Share your win'), findsOneWidget);
    expect(share.shared, isEmpty, reason: 'never a popup');
    await t.tap(find.text('Share your win'));
    await t.pump();
    expect(share.shared.single, contains('play.google.com'));
  });

  testWidgets('a win offers the Double reward, never in the Daily Bout or Training', (WidgetTester t) async {
    final Rigging r = await makeApp();
    await _showResult(t, r);
    expect(find.text('Double your XP'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    for (final FightMode mode in <FightMode>[FightMode.training, FightMode.daily]) {
      final Rigging x = await makeApp();
      await _showResult(t, x, config: journeyConfig(first).copyWith(mode: mode));
      expect(find.text('Double your XP'), findsNothing, reason: mode.name);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a loss never asks for a rating, never offers the reminder, share or Double, and offers the retry', (WidgetTester t) async {
    final FakeReview review = FakeReview();
    final Rigging r = await makeApp(review: review, share: FakeShare(), installedAt: _old, progress: _withWins(9));
    await _showResult(t, r, win: false);
    expect(r.app.fight.value!.won, isFalse);
    expect(review.requested, 0);
    expect(find.text('Remind me to play daily?'), findsNothing);
    expect(find.text('Share your win'), findsNothing);
    expect(find.text('Double your XP'), findsNothing);
    expect(find.text('Try this bout again'), findsOneWidget);
  });
}
