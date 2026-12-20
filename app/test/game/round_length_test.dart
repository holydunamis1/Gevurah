import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/logic/fight_rules.dart';
import 'package:gevurah/game/tuning.dart';

void main() {
  test('a round of the tap game lasts about a minute for every tier', () {
    for (int tier = 1; tier <= 4; tier++) {
      final double seconds = FightTuning.tapExchanges(tier) * GameTuning.tapCycleMs[tier - 1] / 1000;
      expect(seconds, closeTo(GameTuning.roundSeconds, 1.5), reason: 'tier $tier: $seconds s');
    }
    expect(GameTuning.roundSeconds, 60);
  });
}
