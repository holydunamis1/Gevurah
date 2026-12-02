import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/models/progress.dart';
import 'package:gevurah/providers/engagement_provider.dart';

import '../fakes/fakes.dart';
import '../screens/screens_test.dart' show makeApp;

Progress withWins(Progress p, int wins) => p.copyWith(bouts: <String, BoutRecord>{'fear': BoutRecord(stars: 2, wins: wins)});

void main() {
  test('the rating prompt is requested once, recorded, and respects the gap', () async {
    final FakeReview review = FakeReview();
    final r = await makeApp(review: review, installedAt: DateTime(2026, 11, 1));
    final EngagementProvider e = r.app.engagement;
    final Progress p = withWins(r.app.progress.value.progress, 5);
    expect(e.ratingDue(won: true, stars: 2, progress: p), isTrue);
    await e.askRating();
    expect(review.requested, 1);
    expect(r.app.settings.settings.ratingAsks, 1);
    expect(e.ratingDue(won: true, stars: 2, progress: p), isFalse, reason: 'the 90 day gap');
  });

  test('no prompt in the first session, or when the store cannot show it', () async {
    final FakeReview review = FakeReview();
    final r = await makeApp(review: review, installedAt: DateTime(2026, 11, 1), firstSession: true);
    final Progress p = withWins(r.app.progress.value.progress, 5);
    expect(r.app.engagement.ratingDue(won: true, stars: 3, progress: p), isFalse);
    final FakeReview off = FakeReview()..available = false;
    final r2 = await makeApp(review: off, installedAt: DateTime(2026, 11, 1));
    await r2.app.engagement.askRating();
    expect(off.requested, 0);
  });

  test('the reminder offer comes on the third win, once, and never in the first session', () async {
    final r = await makeApp(review: FakeReview(), installedAt: DateTime(2026, 11, 1));
    final EngagementProvider e = r.app.engagement;
    final Progress p = r.app.progress.value.progress;
    expect(e.reminderOfferDue(withWins(p, 2)), isFalse);
    expect(e.reminderOfferDue(withWins(p, 3)), isTrue);
    await e.markReminderOffered();
    expect(e.reminderOfferDue(withWins(p, 4)), isFalse);
    final first = await makeApp(firstSession: true);
    expect(first.app.engagement.reminderOfferDue(withWins(first.app.progress.value.progress, 3)), isFalse);
  });

  test('sharing sends the text to the share sheet', () async {
    final FakeShare share = FakeShare();
    final r = await makeApp(share: share);
    expect(r.app.engagement.canShare, isTrue);
    await r.app.engagement.shareText('hello');
    expect(share.shared, <String>['hello']);
    expect(r.app.engagement.shareLink(), contains('play.google.com'));
  });
}
