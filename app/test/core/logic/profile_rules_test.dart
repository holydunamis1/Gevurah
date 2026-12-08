import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/catalog/cosmetics.dart';
import 'package:gevurah/core/catalog/struggle_catalog.dart';
import 'package:gevurah/core/logic/profile_rules.dart';
import 'package:gevurah/core/models/look.dart';
import 'package:gevurah/core/models/progress.dart';

void main() {
  final Progress fresh = Progress.initial(starterCardIds: const <String>[]);

  test('levels follow the XP curve and stop at the top', () {
    expect(ProfileRules.levelFor(0), 1);
    expect(ProfileRules.levelFor(ProfileRules.xpAt(2) - 1), 1);
    expect(ProfileRules.levelFor(ProfileRules.xpAt(2)), 2);
    expect(ProfileRules.levelFor(1 << 30), ProfileTuning.maxLevel);
    expect(ProfileRules.levelProgress(0), 0);
  });

  test('level 1 changes nothing and higher levels help a little', () {
    expect(ProfileRules.punchDamage(1000, 1), 1000);
    expect(ProfileRules.incomingPercent(14, 1), 14);
    expect(ProfileRules.punchDamage(1000, 20), greaterThan(1000));
    expect(ProfileRules.incomingPercent(14, 20), lessThanOrEqualTo(14));
  });

  test('cosmetics unlock from stars, achievements and bosses and fall back when locked', () {
    final CosmeticDef blue = CosmeticCatalog.byId('glove_blue')!;
    expect(ProfileRules.isUnlocked(blue, fresh), isFalse);
    expect(ProfileRules.isUnlocked(CosmeticCatalog.byId('glove_red')!, fresh), isTrue);
    expect(ProfileRules.isUnlocked(CosmeticCatalog.byId(CosmeticCatalog.trialGlove)!, fresh), isFalse);
    final Progress locked = fresh.copyWith(look: const Look(glove: 'glove_blue', trunks: '', band: '', emblem: 'emblem_laurel'));
    expect(ProfileRules.wornLook(locked).glove, '');
    expect(ProfileRules.wornLook(locked).emblem, '');
    final Progress boss = locked.copyWith(bossWeeks: <String>['w1']);
    expect(ProfileRules.wornLook(boss).emblem, 'emblem_laurel');
  });

  test('the chest opens once a day and the streak grows then resets', () {
    final DateTime d1 = DateTime(2026, 12, 1, 9);
    expect(ProfileRules.chestReady(fresh, d1), isTrue);
    final Progress a = ProfileRules.openChest(fresh, d1);
    expect(a.chestStreak, 1);
    expect(a.xp, ProfileRules.chestXp(1));
    expect(ProfileRules.chestReady(a, d1), isFalse);
    expect(ProfileRules.openChest(a, d1), a);
    final DateTime d2 = DateTime(2026, 12, 2, 9);
    final Progress b = ProfileRules.openChest(a, d2);
    expect(b.chestStreak, 2);
    expect(b.xp, greaterThan(a.xp + ProfileRules.chestXp(1) - 1));
    final Progress c = ProfileRules.openChest(b, DateTime(2026, 12, 5, 9));
    expect(c.chestStreak, 1);
  });

  test('the bonus chest is only offered after the daily chest, once a day', () {
    final DateTime now = DateTime(2026, 12, 1, 9);
    expect(ProfileRules.bonusReady(fresh, now), isFalse);
    final Progress opened = ProfileRules.openChest(fresh, now);
    expect(ProfileRules.bonusReady(opened, now), isTrue);
    final Progress bonus = ProfileRules.openBonus(opened, now);
    expect(bonus.xp, greaterThan(opened.xp));
    expect(ProfileRules.bonusReady(bonus, now), isFalse);
  });

  test('the boss is a tier 3 or 4 opponent and rotates weekly', () {
    final DateTime now = DateTime(2026, 12, 1);
    expect(ProfileRules.bossFor(now).tier, greaterThanOrEqualTo(3));
    expect(ProfileRules.bossFor(now.add(const Duration(days: 7))).id, isNot(ProfileRules.bossFor(now).id));
    expect(ProfileRules.bossBeaten(fresh, now), isFalse);
    expect(ProfileRules.bossBeaten(fresh.copyWith(bossWeeks: <String>[ProfileRules.weekKey(now)]), now), isTrue);
    expect(StruggleCatalog.career, contains(ProfileRules.bossFor(now)));
  });

  test('progress with the new fields survives JSON and old saves still load', () {
    final Progress p = fresh.copyWith(xp: 321, chestDay: '2026-12-01', chestStreak: 3, bonusDay: '2026-12-01', bossWeeks: <String>['w100'], look: const Look(glove: 'glove_red', trunks: 'trunks_gold', band: 'band_none', emblem: 'emblem_cross'));
    expect(Progress.fromJson(p.toJson()), p);
    expect(Progress.fromJson(fresh.toJson()).xp, 0);
  });

  test('boosts stack to the cap, are used one at a time, and survive saving', () {
    Progress p = fresh;
    for (int i = 0; i < 5; i++) {
      p = ProfileRules.addBoost(p, 'wind');
    }
    expect(p.boostCount('wind'), ProfileRules.boostCap);
    expect(ProfileRules.canAddBoost(p, 'wind'), isFalse);
    expect(ProfileRules.addBoost(p, 'nonsense'), p);
    p = ProfileRules.addBoost(p, 'revive');
    expect(ProfileRules.boostTotal(p), ProfileRules.boostCap + 1);
    final Progress back = Progress.fromJson(p.toJson());
    expect(back.boostCount('wind'), ProfileRules.boostCap);
    expect(back.boostCount('revive'), 1);
    p = ProfileRules.useBoost(p, 'revive');
    expect(p.boostCount('revive'), 0);
    expect(p.boosts.containsKey('revive'), isFalse);
    expect(ProfileRules.useBoost(p, 'revive'), p);
  });
}
