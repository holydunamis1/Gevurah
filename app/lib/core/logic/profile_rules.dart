import '../catalog/cosmetics.dart';
import '../catalog/struggle_catalog.dart';
import '../models/exchange_record.dart';
import '../models/fight_config.dart';
import '../models/fight_state.dart';
import '../models/look.dart';
import '../models/progress.dart';
import '../models/struggle_def.dart';
import 'daily_seed.dart';
import 'progression_rules.dart';

/// Tuning for levels, rewards, the chest and the boss. Starting numbers.
abstract final class ProfileTuning {
  static const int maxLevel = 20;

  /// XP needed for level L is xpUnit * (L-1)^2.
  static const int xpUnit = 50;

  /// Each level adds this many percent-halves: +0.5 percent punch damage and
  /// 0.5 percent less damage taken per level above 1 (at most 9.5 percent).
  static const int perLevelHalfPercent = 1;

  /// XP for a win, by tier 1 to 4, plus [xpPerStar] for each star.
  static const List<int> xpWinByTier = <int>[20, 30, 45, 60];
  static const int xpPerStar = 10;
  static const int xpLoss = 5;
  static const int xpDailyWin = 40;
  static const int xpBossFirstWin = 120;

  /// The daily chest: base plus [chestPerStreakDay] for each day of the run, up
  /// to [chestMaxStreak] days.
  static const int chestBase = 30;
  static const int chestPerStreakDay = 10;
  static const int chestMaxStreak = 7;

  /// The boss fights with this much more Weight and hits this much harder (percent).
  static const int bossWeightPercent = 120;
  static const int bossIncomingPercent = 115;

  /// Score parts.
  static const int scorePerPoint = 10;
  static const int scorePerResolve = 5;
  static const int scorePerStar = 100;
  static const int scoreWin = 200;
  static const int scorePerDown = 100;
}

/// Pure rules for the boxer's level, cosmetics, records, boss and daily chest.
abstract final class ProfileRules {
  // ---- level ---------------------------------------------------------------

  static int levelFor(int xp) {
    int level = 1;
    while (level < ProfileTuning.maxLevel && xp >= ProfileTuning.xpUnit * level * level) {
      level++;
    }
    return level;
  }

  /// XP at which [level] begins.
  static int xpAt(int level) => ProfileTuning.xpUnit * (level - 1) * (level - 1);

  /// Fraction (0 to 1) of the way from this level to the next; 1 at the cap.
  static double levelProgress(int xp) {
    final int level = levelFor(xp);
    if (level >= ProfileTuning.maxLevel) {
      return 1;
    }
    final int from = xpAt(level);
    final int to = xpAt(level + 1);
    return ((xp - from) / (to - from)).clamp(0.0, 1.0);
  }

  /// Extra punch damage in percent (a half-percent step per level), as tenths.
  static int punchTenths(int level) => (level.clamp(1, ProfileTuning.maxLevel) - 1) * 5;

  /// Damage taken is this many tenths of a percent lower.
  static int guardTenths(int level) => punchTenths(level);

  /// [damage] scaled up by the level's punch bonus (never below [damage]).
  static int punchDamage(int damage, int level) => damage + (damage * punchTenths(level)) ~/ 1000;

  /// [percent] of damage taken, scaled down by the level's guard bonus.
  static int incomingPercent(int percent, int level) => percent - (percent * guardTenths(level)) ~/ 1000;

  // ---- score and XP --------------------------------------------------------

  /// The score of a finished bout: points of Weight removed, Resolve left, stars,
  /// the win itself, less the downs. Never below zero.
  static int score(FightState s, int stars, bool won) {
    final int points = s.startingWeight <= 0 ? 0 : (((s.startingWeight - s.weight) * 100) ~/ s.startingWeight).clamp(0, 100);
    final int v = points * ProfileTuning.scorePerPoint +
        s.player.resolve * ProfileTuning.scorePerResolve +
        stars * ProfileTuning.scorePerStar +
        (won ? ProfileTuning.scoreWin : 0) -
        s.player.downs * ProfileTuning.scorePerDown;
    return v < 0 ? 0 : v;
  }

  /// XP for a finished bout of any mode that counts (zero for training).
  static int xpFor(FightConfig config, FightState state, int stars) {
    if (config.mode == FightMode.training || config.mode == FightMode.endurance) {
      return 0;
    }
    final bool won = ProgressionRules.isWin(state.end);
    if (!won) {
      return ProfileTuning.xpLoss;
    }
    if (config.mode == FightMode.daily) {
      return ProfileTuning.xpDailyWin + stars * ProfileTuning.xpPerStar;
    }
    final StruggleDef? s = StruggleCatalog.byId(config.struggleId);
    final int tier = (s?.tier ?? 1).clamp(1, 4);
    return ProfileTuning.xpWinByTier[tier - 1] + stars * ProfileTuning.xpPerStar;
  }

  // ---- cosmetics -----------------------------------------------------------

  static bool isUnlocked(CosmeticDef c, Progress p) {
    switch (c.unlock) {
      case UnlockKind.free:
        return true;
      case UnlockKind.stars:
        return p.totalStars >= c.needStars;
      case UnlockKind.achievement:
        return p.achievements.contains(c.needAchievement);
      case UnlockKind.boss:
        return p.bossWeeks.isNotEmpty;
      case UnlockKind.ad:
        return false;
    }
  }

  /// The look the boxer really wears: anything not unlocked falls back to the default.
  static Look wornLook(Progress p) {
    String pick(String id, CosmeticSlot slot) {
      final CosmeticDef? c = CosmeticCatalog.byId(id);
      return c != null && c.slot == slot && isUnlocked(c, p) ? id : '';
    }

    return Look(
      glove: pick(p.look.glove, CosmeticSlot.glove),
      trunks: pick(p.look.trunks, CosmeticSlot.trunks),
      band: pick(p.look.band, CosmeticSlot.band),
      emblem: pick(p.look.emblem, CosmeticSlot.emblem),
    );
  }

  // ---- boss of the week ----------------------------------------------------

  /// The week of [date]: whole weeks since 2024-01-01 (a Monday).
  static int weekIndex(DateTime date) => DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(2024, 1, 1)).inDays ~/ 7;

  static String weekKey(DateTime date) => 'w${weekIndex(date)}';

  /// The boss of [date]'s week: a tier 3 or tier 4 opponent, in turn.
  static StruggleDef bossFor(DateTime date) {
    final List<StruggleDef> pool = StruggleCatalog.career.where((StruggleDef s) => s.tier >= 3).toList(growable: false);
    return pool[weekIndex(date) % pool.length];
  }

  static bool bossBeaten(Progress p, DateTime date) => p.bossWeeks.contains(weekKey(date));

  // ---- daily chest ---------------------------------------------------------

  static bool chestReady(Progress p, DateTime now) => p.chestDay != DailySeed.dateKey(now);

  /// The run of days the next opening would make.
  static int nextStreak(Progress p, DateTime now) {
    final String yesterday = DailySeed.dateKey(DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1)));
    return p.chestDay == yesterday ? p.chestStreak + 1 : 1;
  }

  static int chestXp(int streak) => ProfileTuning.chestBase + ProfileTuning.chestPerStreakDay * (streak.clamp(1, ProfileTuning.chestMaxStreak) - 1);

  /// Opens today's chest. Does nothing when it was already opened today.
  static Progress openChest(Progress p, DateTime now) {
    if (!chestReady(p, now)) {
      return p;
    }
    final int streak = nextStreak(p, now);
    return p.copyWith(chestDay: DailySeed.dateKey(now), chestStreak: streak, xp: p.xp + chestXp(streak));
  }

  static bool bonusReady(Progress p, DateTime now) => !chestReady(p, now) && p.bonusDay != DailySeed.dateKey(now);

  /// Opens the bonus chest (rewarded): the same XP again, once a day, after the daily one.
  static Progress openBonus(Progress p, DateTime now) {
    if (!bonusReady(p, now)) {
      return p;
    }
    return p.copyWith(bonusDay: DailySeed.dateKey(now), xp: p.xp + chestXp(p.chestStreak));
  }

  // ---- boosts (rewarded, stored) -------------------------------------------

  /// Most of each boost a player can hold.
  static const int boostCap = 3;
  static const List<String> boostIds = <String>['wind', 'glove', 'star', 'head', 'revive'];

  static bool canAddBoost(Progress p, String id) => p.boostCount(id) < boostCap;

  /// One more [id], unless the player already holds the cap.
  static Progress addBoost(Progress p, String id) {
    if (!boostIds.contains(id) || !canAddBoost(p, id)) {
      return p;
    }
    return p.copyWith(boosts: <String, int>{...p.boosts, id: p.boostCount(id) + 1});
  }

  /// Uses one [id]; unchanged when none is held.
  static Progress useBoost(Progress p, String id) {
    final int n = p.boostCount(id);
    if (n <= 0) {
      return p;
    }
    final Map<String, int> next = <String, int>{...p.boosts};
    if (n == 1) {
      next.remove(id);
    } else {
      next[id] = n - 1;
    }
    return p.copyWith(boosts: next);
  }

  /// Boosts held, all kinds together.
  static int boostTotal(Progress p) => p.boosts.values.fold(0, (int a, int b) => a + b);

  // ---- a finished bout -----------------------------------------------------

  /// Adds what a finished bout earns on top of ProgressionRules.applyResult:
  /// the XP, the best score and the quickest knockout for the opponent, and the
  /// boss week. Returns the new progress and the XP gained.
  static (Progress, int) applyBout(Progress p, FightConfig config, FightState state, List<ExchangeRecord> history, {required int elapsedSeconds, required DateTime now}) {
    if (!state.isFinished) {
      return (p, 0);
    }
    final bool won = ProgressionRules.isWin(state.end);
    final int stars = ProgressionRules.stars(state, history, starChance: config.starChance);
    int xp = xpFor(config, state, stars);
    Progress out = p;
    final bool counts = config.mode == FightMode.journey || config.mode == FightMode.trials || config.mode == FightMode.sparring;
    if (counts && won) {
      final BoutRecord old = p.bouts[config.struggleId] ?? const BoutRecord(stars: 0, wins: 0);
      final int sc = score(state, stars, won);
      final int ko = state.end == FightEnd.struggleDefeated && elapsedSeconds > 0 ? elapsedSeconds : 0;
      final BoutRecord next = BoutRecord(
        stars: old.stars,
        wins: old.wins,
        bestScore: sc > old.bestScore ? sc : old.bestScore,
        fastestKoSeconds: ko > 0 && (old.fastestKoSeconds == 0 || ko < old.fastestKoSeconds) ? ko : old.fastestKoSeconds,
      );
      out = out.copyWith(bouts: <String, BoutRecord>{...out.bouts, config.struggleId: next});
    }
    if (config.boss && won) {
      final String week = weekKey(now);
      if (!out.bossWeeks.contains(week)) {
        out = out.copyWith(bossWeeks: <String>[...out.bossWeeks, week]);
        xp += ProfileTuning.xpBossFirstWin;
      }
    }
    return (xp == 0 ? out : out.copyWith(xp: out.xp + xp), xp);
  }
}
