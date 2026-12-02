import '../core/config/app_config.dart';
import '../core/logic/rating_policy.dart';
import '../core/models/progress.dart';
import '../core/ports/clock_port.dart';
import '../core/ports/review_port.dart';
import '../core/ports/share_port.dart';
import 'settings_provider.dart';

/// Rating prompt, sharing and the one reminder offer. Each is optional on a
/// platform that lacks it; a failure is never shown to the player.
class EngagementProvider {
  EngagementProvider({
    required this.settings,
    required this.clock,
    this.review,
    this.share,
    this.installedAt,
    this.firstSession = false,
    this.android = true,
  });

  final SettingsProvider settings;
  final ClockPort clock;
  final ReviewPort? review;
  final SharePort? share;

  /// When the game was first opened; null if unknown (the rating prompt then never fires).
  final DateTime? installedAt;
  final bool firstSession;
  final bool android;

  /// Whether the Rate row is shown: the iOS listing needs the App Store ID.
  bool get canRate => review != null && (android || AppConfig.appStoreId.isNotEmpty);
  bool get canShare => share != null;

  static int wonBouts(Progress p) => p.bouts.values.fold(0, (int sum, BoutRecord r) => sum + r.wins);

  /// True when the store's rating prompt may be requested after this bout.
  bool ratingDue({required bool won, required int stars, required Progress progress}) {
    if (review == null) {
      return false;
    }
    final String last = settings.settings.lastRatingAsk;
    return RatingPolicy.shouldAsk(
      now: clock.now(),
      installedAt: installedAt,
      firstSession: firstSession,
      won: won,
      stars: stars,
      wonBouts: wonBouts(progress),
      asks: settings.settings.ratingAsks,
      lastAsk: last.isEmpty ? null : DateTime.tryParse(last),
    );
  }

  /// Requests the store's prompt and records the ask. Never throws.
  Future<void> askRating() async {
    await settings.update((s) => s.copyWith(ratingAsks: s.ratingAsks + 1, lastRatingAsk: clock.now().toIso8601String()));
    try {
      if (await review!.isAvailable()) {
        await review!.requestReview();
      }
    } on Object {
      // The store decides; nothing to show.
    }
  }

  /// The Settings row: straight to the store page.
  Future<void> openStore() async {
    try {
      await review?.openStoreListing();
    } on Object {
      // Nothing to show.
    }
  }

  Future<void> shareText(String text) async {
    try {
      await share?.shareText(text);
    } on Object {
      // Nothing to show.
    }
  }

  String shareLink() => AppConfig.shareLink(android: android);

  /// The "Remind me to play daily?" offer: once, on the third win or later, not
  /// in the first session, and only if reminders are not already on.
  bool reminderOfferDue(Progress progress) =>
      !firstSession && !settings.settings.reminderOffered && !settings.settings.remindersOn && wonBouts(progress) >= 3;

  Future<void> markReminderOffered() => settings.update((s) => s.copyWith(reminderOffered: true));
}
