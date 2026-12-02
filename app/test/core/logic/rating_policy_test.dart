import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/logic/rating_policy.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 10, 12);
  final DateTime old = now.subtract(const Duration(days: 10));

  bool ask({
    DateTime? installedAt,
    bool firstSession = false,
    bool won = true,
    int stars = 2,
    int wonBouts = 5,
    int asks = 0,
    DateTime? lastAsk,
    bool noInstall = false,
  }) =>
      RatingPolicy.shouldAsk(now: now, installedAt: noInstall ? null : (installedAt ?? old), firstSession: firstSession, won: won, stars: stars, wonBouts: wonBouts, asks: asks, lastAsk: lastAsk);

  test('asks after a good win once every condition holds', () {
    expect(ask(), isTrue);
    expect(ask(stars: 3), isTrue);
  });

  test('never after a loss, in the first session or with an unknown install date', () {
    expect(ask(won: false), isFalse);
    expect(ask(firstSession: true), isFalse);
    expect(ask(noInstall: true), isFalse);
  });

  test('needs 2 stars, 5 won bouts and 3 days since install', () {
    expect(ask(stars: 1), isFalse);
    expect(ask(wonBouts: 4), isFalse);
    expect(ask(installedAt: now.subtract(const Duration(days: 2, hours: 23))), isFalse);
    expect(ask(installedAt: now.subtract(const Duration(days: 3))), isTrue);
  });

  test('at most 3 asks, at least 90 days apart', () {
    expect(ask(asks: 3), isFalse);
    expect(ask(asks: 2, lastAsk: now.subtract(const Duration(days: 89))), isFalse);
    expect(ask(asks: 2, lastAsk: now.subtract(const Duration(days: 90))), isTrue);
    expect(ask(asks: 1), isTrue);
  });
}
