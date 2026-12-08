import 'loadout.dart';
import 'look.dart';
import 'model_utils.dart';

/// Best result and win count for one struggle.
class BoutRecord {
  const BoutRecord({required this.stars, required this.wins, this.bestScore = 0, this.fastestKoSeconds = 0});

  factory BoutRecord.fromJson(Map<String, Object?> json) {
    final int stars = readInt(json, 'stars');
    if (stars < 0 || stars > 3) {
      throw FormatException('Stars out of range: $stars');
    }
    return BoutRecord(
      stars: stars,
      wins: readInt(json, 'wins'),
      bestScore: json['bestScore'] is int ? json['bestScore']! as int : 0,
      fastestKoSeconds: json['fastestKo'] is int ? json['fastestKo']! as int : 0,
    );
  }

  /// Best stars, 0 to 3. Stars measure skill only.
  final int stars;
  final int wins;

  /// The best score of a win (see ProfileRules.score); zero when none yet.
  final int bestScore;

  /// The quickest knockout in seconds; zero when there is none yet.
  final int fastestKoSeconds;

  Map<String, Object?> toJson() => <String, Object?>{
        'stars': stars,
        'wins': wins,
        if (bestScore > 0) 'bestScore': bestScore,
        if (fastestKoSeconds > 0) 'fastestKo': fastestKoSeconds,
      };

  @override
  bool operator ==(Object other) =>
      other is BoutRecord && other.stars == stars && other.wins == wins && other.bestScore == bestScore && other.fastestKoSeconds == fastestKoSeconds;

  @override
  int get hashCode => Object.hash(stars, wins, bestScore, fastestKoSeconds);
}

/// One day of Daily Bout history.
class DailyRecord {
  const DailyRecord({required this.dateKey, required this.completed, required this.stars});

  factory DailyRecord.fromJson(Map<String, Object?> json) => DailyRecord(
        dateKey: readString(json, 'dateKey'),
        completed: readBool(json, 'completed'),
        stars: readInt(json, 'stars'),
      );

  /// "yyyy-mm-dd".
  final String dateKey;
  final bool completed;
  final int stars;

  Map<String, Object?> toJson() =>
      <String, Object?>{'dateKey': dateKey, 'completed': completed, 'stars': stars};

  @override
  bool operator ==(Object other) =>
      other is DailyRecord && other.dateKey == dateKey && other.completed == completed && other.stars == stars;

  @override
  int get hashCode => Object.hash(dateKey, completed, stars);
}

/// The saved career. Stored as one JSON file with [schemaVersion].
class Progress {
  const Progress({
    required this.schemaVersion,
    required this.bouts,
    required this.tiersCleared,
    required this.cardsEarned,
    required this.dailyHistory,
    required this.achievements,
    required this.loadout,
    this.enduranceBest = 0,
    this.xp = 0,
    this.look = const Look.standard(),
    this.chestDay = '',
    this.chestStreak = 0,
    this.bonusDay = '',
    this.bossWeeks = const <String>[],
    this.boosts = const <String, int>{},
  });

  /// A new player's progress with the starter cards owned.
  factory Progress.initial({required List<String> starterCardIds}) => Progress(
        schemaVersion: currentSchemaVersion,
        bouts: const <String, BoutRecord>{},
        tiersCleared: const <int>[],
        cardsEarned: List<String>.unmodifiable(starterCardIds),
        dailyHistory: const <DailyRecord>[],
        achievements: const <String>[],
        loadout: const Loadout.empty(),
      );

  factory Progress.fromJson(Map<String, Object?> json) {
    final Map<String, BoutRecord> bouts = <String, BoutRecord>{};
    for (final MapEntry<String, Object?> e in readMap(json, 'bouts').entries) {
      final Object? v = e.value;
      if (v is! Map<String, Object?>) {
        throw FormatException('Bad bout record for "${e.key}"');
      }
      bouts[e.key] = BoutRecord.fromJson(v);
    }
    final List<int> tiers = <int>[];
    for (final Object? v in readList(json, 'tiersCleared')) {
      if (v is! int) {
        throw FormatException('Bad tier "$v"');
      }
      tiers.add(v);
    }
    final List<DailyRecord> daily = <DailyRecord>[];
    for (final Object? v in readList(json, 'dailyHistory')) {
      if (v is! Map<String, Object?>) {
        throw FormatException('Bad daily record');
      }
      daily.add(DailyRecord.fromJson(v));
    }
    return Progress(
      schemaVersion: readInt(json, 'schemaVersion'),
      bouts: bouts,
      tiersCleared: tiers,
      cardsEarned: readStringList(json, 'cardsEarned'),
      dailyHistory: daily,
      achievements: readStringList(json, 'achievements'),
      loadout: Loadout.fromJson(readMap(json, 'loadout')),
      enduranceBest: json['enduranceBest'] is int ? json['enduranceBest']! as int : 0,
      xp: json['xp'] is int ? json['xp']! as int : 0,
      look: json['look'] is Map<String, Object?> ? Look.fromJson(json['look']! as Map<String, Object?>) : const Look.standard(),
      chestDay: json['chestDay'] is String ? json['chestDay']! as String : '',
      chestStreak: json['chestStreak'] is int ? json['chestStreak']! as int : 0,
      bonusDay: json['bonusDay'] is String ? json['bonusDay']! as String : '',
      bossWeeks: json['bossWeeks'] is List<Object?> ? readStringList(json, 'bossWeeks') : const <String>[],
      boosts: _readBoosts(json['boosts']),
    );
  }

  static Map<String, int> _readBoosts(Object? raw) {
    final Map<String, int> out = <String, int>{};
    if (raw is Map<String, Object?>) {
      for (final MapEntry<String, Object?> e in raw.entries) {
        final Object? v = e.value;
        if (v is int && v > 0) {
          out[e.key] = v;
        }
      }
    }
    return Map<String, int>.unmodifiable(out);
  }

  /// The schema the app writes. Migrations in p2c move older files up to it.
  static const int currentSchemaVersion = 1;

  final int schemaVersion;

  /// Keyed by struggle id.
  final Map<String, BoutRecord> bouts;
  final List<int> tiersCleared;
  final List<String> cardsEarned;
  final List<DailyRecord> dailyHistory;
  final List<String> achievements;
  final Loadout loadout;

  /// The most exchanges answered in one Endurance run. Optional in older
  /// saves, which read as zero.
  final int enduranceBest;

  /// Experience earned from fights, the daily chest and the boss. Older saves
  /// read as zero.
  final int xp;

  /// The cosmetics worn.
  final Look look;

  /// The day (yyyy-mm-dd) the daily chest was last opened, and the run of
  /// consecutive days it has been opened.
  final String chestDay;
  final int chestStreak;

  /// The day the bonus chest (rewarded ad) was last opened.
  final String bonusDay;

  /// The weeks (like "2026-W49") whose boss has been beaten.
  final List<String> bossWeeks;

  /// Rewarded boosts the player holds, by id ('wind', 'glove', 'star', 'head',
  /// 'revive'); each is kept until used, up to a small cap.
  final Map<String, int> boosts;

  int boostCount(String id) => boosts[id] ?? 0;

  bool ownsCard(String id) => cardsEarned.contains(id);

  int starsFor(String struggleId) => bouts[struggleId]?.stars ?? 0;

  int get totalStars => bouts.values.fold(0, (int sum, BoutRecord r) => sum + r.stars);

  Progress copyWith({
    int? schemaVersion,
    Map<String, BoutRecord>? bouts,
    List<int>? tiersCleared,
    List<String>? cardsEarned,
    List<DailyRecord>? dailyHistory,
    List<String>? achievements,
    Loadout? loadout,
    int? enduranceBest,
    int? xp,
    Look? look,
    String? chestDay,
    int? chestStreak,
    String? bonusDay,
    List<String>? bossWeeks,
    Map<String, int>? boosts,
  }) {
    return Progress(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      bouts: bouts ?? this.bouts,
      tiersCleared: tiersCleared ?? this.tiersCleared,
      cardsEarned: cardsEarned ?? this.cardsEarned,
      dailyHistory: dailyHistory ?? this.dailyHistory,
      achievements: achievements ?? this.achievements,
      loadout: loadout ?? this.loadout,
      enduranceBest: enduranceBest ?? this.enduranceBest,
      xp: xp ?? this.xp,
      look: look ?? this.look,
      chestDay: chestDay ?? this.chestDay,
      chestStreak: chestStreak ?? this.chestStreak,
      bonusDay: bonusDay ?? this.bonusDay,
      bossWeeks: bossWeeks ?? this.bossWeeks,
      boosts: boosts ?? this.boosts,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'schemaVersion': schemaVersion,
        'bouts': <String, Object?>{for (final MapEntry<String, BoutRecord> e in bouts.entries) e.key: e.value.toJson()},
        'tiersCleared': tiersCleared,
        'cardsEarned': cardsEarned,
        'dailyHistory': dailyHistory.map((DailyRecord d) => d.toJson()).toList(),
        'achievements': achievements,
        'loadout': loadout.toJson(),
        'enduranceBest': enduranceBest,
        if (xp != 0) 'xp': xp,
        if (look != const Look.standard()) 'look': look.toJson(),
        if (chestDay.isNotEmpty) 'chestDay': chestDay,
        if (chestStreak != 0) 'chestStreak': chestStreak,
        if (bonusDay.isNotEmpty) 'bonusDay': bonusDay,
        if (bossWeeks.isNotEmpty) 'bossWeeks': bossWeeks,
        if (boosts.isNotEmpty) 'boosts': boosts,
      };

  @override
  bool operator ==(Object other) =>
      other is Progress &&
      other.schemaVersion == schemaVersion &&
      mapEq(other.bouts, bouts) &&
      listEq(other.tiersCleared, tiersCleared) &&
      listEq(other.cardsEarned, cardsEarned) &&
      listEq(other.dailyHistory, dailyHistory) &&
      listEq(other.achievements, achievements) &&
      other.loadout == loadout &&
      other.enduranceBest == enduranceBest &&
      other.xp == xp &&
      other.look == look &&
      other.chestDay == chestDay &&
      other.chestStreak == chestStreak &&
      other.bonusDay == bonusDay &&
      listEq(other.bossWeeks, bossWeeks) &&
      mapEq(other.boosts, boosts);

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        mapHash(bouts),
        listHash(tiersCleared),
        listHash(cardsEarned),
        listHash(dailyHistory),
        listHash(achievements),
        loadout,
        enduranceBest,
        xp,
        look,
        chestDay,
        chestStreak,
        bonusDay,
        listHash(bossWeeks),
        mapHash(boosts),
      );
}
