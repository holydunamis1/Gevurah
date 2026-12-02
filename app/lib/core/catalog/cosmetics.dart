/// Where a cosmetic is worn.
enum CosmeticSlot { glove, trunks, band, emblem }

/// How a cosmetic is unlocked. Unlocks are worked out from the saved career,
/// never stored, so a cosmetic can never be lost or granted twice.
enum UnlockKind { free, stars, achievement, boss, ad }

/// One thing the boxer can wear.
class CosmeticDef {
  const CosmeticDef({required this.id, required this.slot, required this.colorValue, this.unlock = UnlockKind.free, this.needStars = 0, this.needAchievement = ''});

  final String id;
  final CosmeticSlot slot;

  /// 0xAARRGGBB; emblems use it for their colour.
  final int colorValue;
  final UnlockKind unlock;
  final int needStars;
  final String needAchievement;

  String get nameKey => 'cosmetic_$id';
}

abstract final class CosmeticCatalog {
  /// The id the Glove trial (rewarded ad) puts on for one bout.
  static const String trialGlove = 'glove_trial';

  static const List<CosmeticDef> all = <CosmeticDef>[
    CosmeticDef(id: 'glove_red', slot: CosmeticSlot.glove, colorValue: 0xFFD32F2F),
    CosmeticDef(id: 'glove_blue', slot: CosmeticSlot.glove, colorValue: 0xFF1E88E5, unlock: UnlockKind.stars, needStars: 5),
    CosmeticDef(id: 'glove_green', slot: CosmeticSlot.glove, colorValue: 0xFF2E7D32, unlock: UnlockKind.stars, needStars: 15),
    CosmeticDef(id: 'glove_gold', slot: CosmeticSlot.glove, colorValue: 0xFFFFB300, unlock: UnlockKind.stars, needStars: 40),
    CosmeticDef(id: 'glove_black', slot: CosmeticSlot.glove, colorValue: 0xFF263238, unlock: UnlockKind.achievement, needAchievement: 'perfect_run'),
    CosmeticDef(id: trialGlove, slot: CosmeticSlot.glove, colorValue: 0xFF00E5FF, unlock: UnlockKind.ad),
    CosmeticDef(id: 'trunks_gold', slot: CosmeticSlot.trunks, colorValue: 0xFFF9A825),
    CosmeticDef(id: 'trunks_white', slot: CosmeticSlot.trunks, colorValue: 0xFFF5F5F5, unlock: UnlockKind.stars, needStars: 3),
    CosmeticDef(id: 'trunks_purple', slot: CosmeticSlot.trunks, colorValue: 0xFF7E57C2, unlock: UnlockKind.stars, needStars: 10),
    CosmeticDef(id: 'trunks_crimson', slot: CosmeticSlot.trunks, colorValue: 0xFFB71C1C, unlock: UnlockKind.stars, needStars: 25),
    CosmeticDef(id: 'trunks_navy', slot: CosmeticSlot.trunks, colorValue: 0xFF1A237E, unlock: UnlockKind.achievement, needAchievement: 'first_win'),
    CosmeticDef(id: 'band_none', slot: CosmeticSlot.band, colorValue: 0x00000000),
    CosmeticDef(id: 'band_red', slot: CosmeticSlot.band, colorValue: 0xFFE53935, unlock: UnlockKind.stars, needStars: 2),
    CosmeticDef(id: 'band_white', slot: CosmeticSlot.band, colorValue: 0xFFFAFAFA, unlock: UnlockKind.stars, needStars: 8),
    CosmeticDef(id: 'band_gold', slot: CosmeticSlot.band, colorValue: 0xFFFFC107, unlock: UnlockKind.stars, needStars: 30),
    CosmeticDef(id: 'emblem_none', slot: CosmeticSlot.emblem, colorValue: 0x00000000),
    CosmeticDef(id: 'emblem_cross', slot: CosmeticSlot.emblem, colorValue: 0xFFFFFFFF),
    CosmeticDef(id: 'emblem_star', slot: CosmeticSlot.emblem, colorValue: 0xFFFFD54F, unlock: UnlockKind.stars, needStars: 10),
    CosmeticDef(id: 'emblem_crown', slot: CosmeticSlot.emblem, colorValue: 0xFFFFC107, unlock: UnlockKind.stars, needStars: 40),
    CosmeticDef(id: 'emblem_flame', slot: CosmeticSlot.emblem, colorValue: 0xFFFF7043, unlock: UnlockKind.achievement, needAchievement: 'tier_4'),
    CosmeticDef(id: 'emblem_laurel', slot: CosmeticSlot.emblem, colorValue: 0xFF9CCC65, unlock: UnlockKind.boss),
  ];

  static CosmeticDef? byId(String id) {
    for (final CosmeticDef c in all) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }

  static List<CosmeticDef> forSlot(CosmeticSlot slot) => all.where((CosmeticDef c) => c.slot == slot && c.unlock != UnlockKind.ad).toList(growable: false);
}
