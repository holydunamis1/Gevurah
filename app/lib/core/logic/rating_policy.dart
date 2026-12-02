/// When the store's rating prompt may be requested. Pure: everything it needs
/// is passed in, so every rule can be tested over a calendar of cases.
abstract final class RatingPolicy {
  static const int minStars = 2;
  static const int minDaysSinceInstall = 3;
  static const int minWonBouts = 5;
  static const int maxAsks = 3;
  static const int minDaysBetweenAsks = 90;

  /// True only right after a win worth [minStars] or more, never in the first
  /// session, 3+ days after install, with 5+ won bouts, at most 3 asks and 90+
  /// days apart. [lastAsk] is null if never asked, [installedAt] null if unknown.
  static bool shouldAsk({
    required DateTime now,
    required DateTime? installedAt,
    required bool firstSession,
    required bool won,
    required int stars,
    required int wonBouts,
    required int asks,
    required DateTime? lastAsk,
  }) {
    if (!won || firstSession || installedAt == null) {
      return false;
    }
    if (stars < minStars || wonBouts < minWonBouts || asks >= maxAsks) {
      return false;
    }
    if (now.difference(installedAt).inDays < minDaysSinceInstall) {
      return false;
    }
    if (lastAsk != null && now.difference(lastAsk).inDays < minDaysBetweenAsks) {
      return false;
    }
    return true;
  }
}
