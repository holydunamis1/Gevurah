import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/logic/fight_rules.dart';
import 'package:gevurah/game/tuning.dart';

void main() {
  test('a round of the tap game lasts about 45 seconds for every tier, and rounds two and three are shorter', () {
    for (int tier = 1; tier <= 4; tier++) {
      final double seconds = FightTuning.tapExchanges(tier) * GameTuning.tapCycleMs[tier - 1] / 1000;
      expect(seconds, closeTo(45, 1.5), reason: 'tier $tier: $seconds s');
    }
    expect(<int>[1, 2, 3].map(GameTuning.roundSecondsFor), <int>[45, 40, 35]);
    expect(GameTuning.roundPace(2), closeTo(40 / 45, 1e-9));
  });
}
