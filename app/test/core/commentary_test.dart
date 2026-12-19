import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/commentary/commentary.dart';

void main() {
  test('a quiet moment is voiced, with the first wording', () {
    final CommentaryEngine e = CommentaryEngine();
    final CommentaryLine? l = e.offer(CommentaryMoment.windUp, 1000);
    expect(l, isNotNull);
    expect(l!.moment, CommentaryMoment.windUp);
    expect(l.variant, 0);
  });

  test('two ordinary calls closer than the minimum gap: the second stays quiet', () {
    final CommentaryEngine e = CommentaryEngine(minGapMs: 3500);
    expect(e.offer(CommentaryMoment.windUp, 0), isNotNull);
    expect(e.offer(CommentaryMoment.perfectBlock, 1000), isNull);
    expect(e.offer(CommentaryMoment.perfectBlock, 4000), isNotNull);
  });

  test('a more important call cuts in on a less important one', () {
    final CommentaryEngine e = CommentaryEngine();
    expect(e.offer(CommentaryMoment.windUp, 0), isNotNull);
    expect(e.offer(CommentaryMoment.superPunch, 500), isNotNull);
    expect(e.offer(CommentaryMoment.foeDown, 800), isNotNull);
    expect(e.offer(CommentaryMoment.combo, 900), isNull);
  });

  test('the same moment is not called again until the repeat gap has passed, and its wording alternates', () {
    final CommentaryEngine e = CommentaryEngine(minGapMs: 1000, repeatGapMs: 10000);
    expect(e.offer(CommentaryMoment.combo, 0)!.variant, 0);
    expect(e.offer(CommentaryMoment.combo, 5000), isNull);
    expect(e.offer(CommentaryMoment.combo, 11000)!.variant, 1);
    expect(e.offer(CommentaryMoment.combo, 22000)!.variant, 0);
  });

  test('knockouts and results are called even inside the repeat gap', () {
    final CommentaryEngine e = CommentaryEngine(minGapMs: 100, repeatGapMs: 10000);
    expect(e.offer(CommentaryMoment.playerDown, 0), isNotNull);
    expect(e.offer(CommentaryMoment.playerDown, 200), isNotNull);
  });

  test('reset starts a new bout', () {
    final CommentaryEngine e = CommentaryEngine();
    e.offer(CommentaryMoment.combo, 0);
    e.reset();
    expect(e.offer(CommentaryMoment.combo, 10)!.variant, 0);
  });

  test('every moment has a priority', () {
    for (final CommentaryMoment m in CommentaryMoment.values) {
      expect(CommentaryEngine.priorityOf(m), inInclusiveRange(1, 3));
    }
  });
}
