import 'model_utils.dart';

/// Theme choice: follow the device, or force light or dark.
enum ThemeChoice { system, light, dark }

/// User settings, stored as key-value pairs.
class SettingsModel {
  const SettingsModel({
    this.themeChoice = ThemeChoice.system,
    this.localeCode,
    this.timingAssist = false,
    this.soundOn = true,
    this.musicOn = true,
    this.hapticsOn = true,
    this.commentaryOn = true,
    this.remindersOn = false,
    this.reminderMinuteOfDay = defaultReminderMinute,
    this.onboardingDone = false,
    this.trainingDone = const <String>[],
    this.dailyRestoredOn = '',
    this.ratingAsks = 0,
    this.lastRatingAsk = '',
    this.reminderOffered = false,
  });

  factory SettingsModel.fromJson(Map<String, Object?> json) {
    final int minute = readInt(json, 'reminderMinuteOfDay');
    if (minute < 0 || minute >= 24 * 60) {
      throw FormatException('Reminder minute out of range: $minute');
    }
    return SettingsModel(
      themeChoice: readEnum(ThemeChoice.values, json, 'themeChoice'),
      localeCode: readOptString(json, 'localeCode'),
      timingAssist: readBool(json, 'timingAssist'),
      soundOn: readBool(json, 'soundOn'),
      musicOn: readBool(json, 'musicOn'),
      hapticsOn: readBool(json, 'hapticsOn'),
      commentaryOn: json.containsKey('commentaryOn') ? readBool(json, 'commentaryOn') : true,
      remindersOn: readBool(json, 'remindersOn'),
      reminderMinuteOfDay: minute,
      onboardingDone: json['onboardingDone'] == true,
      trainingDone: json['trainingDone'] is List ? readStringList(json, 'trainingDone') : const <String>[],
      dailyRestoredOn: json['dailyRestoredOn'] is String ? json['dailyRestoredOn']! as String : '',
      ratingAsks: json['ratingAsks'] is int ? json['ratingAsks']! as int : 0,
      lastRatingAsk: json['lastRatingAsk'] is String ? json['lastRatingAsk']! as String : '',
      reminderOffered: json['reminderOffered'] == true,
    );
  }

  /// 20:00.
  static const int defaultReminderMinute = 20 * 60;

  final ThemeChoice themeChoice;

  /// Null follows the device language.
  final String? localeCode;

  /// Widens every timing window by 40 ms.
  final bool timingAssist;
  final bool soundOn;
  final bool musicOn;
  final bool hapticsOn;

  /// Spoken commentary during bouts (the phone's own voice, when it has one).
  final bool commentaryOn;

  /// The opt-in Daily Bout reminder.
  final bool remindersOn;
  final int reminderMinuteOfDay;

  /// Whether the first-run screen has been completed. Optional in older
  /// saves, which read as not done.
  final bool onboardingDone;

  /// Ids of the Training lessons the player has completed.
  final List<String> trainingDone;

  /// Date key of the last Daily day restored with a rewarded ad (empty if never).
  final String dailyRestoredOn;

  /// How many times the store's rating prompt was requested, and when last (ISO 8601, empty if never).
  final int ratingAsks;
  final String lastRatingAsk;

  /// The one "Remind me to play daily?" offer after the third win was shown.
  final bool reminderOffered;

  SettingsModel copyWith({
    ThemeChoice? themeChoice,
    String? localeCode,
    bool clearLocale = false,
    bool? timingAssist,
    bool? soundOn,
    bool? musicOn,
    bool? hapticsOn,
    bool? commentaryOn,
    bool? remindersOn,
    int? reminderMinuteOfDay,
    bool? onboardingDone,
    List<String>? trainingDone,
    String? dailyRestoredOn,
    int? ratingAsks,
    String? lastRatingAsk,
    bool? reminderOffered,
  }) {
    return SettingsModel(
      themeChoice: themeChoice ?? this.themeChoice,
      localeCode: clearLocale ? null : (localeCode ?? this.localeCode),
      timingAssist: timingAssist ?? this.timingAssist,
      soundOn: soundOn ?? this.soundOn,
      musicOn: musicOn ?? this.musicOn,
      hapticsOn: hapticsOn ?? this.hapticsOn,
      commentaryOn: commentaryOn ?? this.commentaryOn,
      remindersOn: remindersOn ?? this.remindersOn,
      reminderMinuteOfDay: reminderMinuteOfDay ?? this.reminderMinuteOfDay,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      trainingDone: trainingDone ?? this.trainingDone,
      dailyRestoredOn: dailyRestoredOn ?? this.dailyRestoredOn,
      ratingAsks: ratingAsks ?? this.ratingAsks,
      lastRatingAsk: lastRatingAsk ?? this.lastRatingAsk,
      reminderOffered: reminderOffered ?? this.reminderOffered,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'themeChoice': themeChoice.name,
        'localeCode': localeCode,
        'timingAssist': timingAssist,
        'soundOn': soundOn,
        'musicOn': musicOn,
        'hapticsOn': hapticsOn,
        'commentaryOn': commentaryOn,
        'remindersOn': remindersOn,
        'reminderMinuteOfDay': reminderMinuteOfDay,
        'onboardingDone': onboardingDone,
        'trainingDone': trainingDone,
        'dailyRestoredOn': dailyRestoredOn,
        'ratingAsks': ratingAsks,
        'lastRatingAsk': lastRatingAsk,
        'reminderOffered': reminderOffered,
      };

  @override
  bool operator ==(Object other) =>
      other is SettingsModel &&
      other.themeChoice == themeChoice &&
      other.localeCode == localeCode &&
      other.timingAssist == timingAssist &&
      other.soundOn == soundOn &&
      other.musicOn == musicOn &&
      other.hapticsOn == hapticsOn &&
      other.commentaryOn == commentaryOn &&
      other.remindersOn == remindersOn &&
      other.reminderMinuteOfDay == reminderMinuteOfDay &&
      other.onboardingDone == onboardingDone &&
      listEq(other.trainingDone, trainingDone) &&
      other.dailyRestoredOn == dailyRestoredOn &&
      other.ratingAsks == ratingAsks &&
      other.lastRatingAsk == lastRatingAsk &&
      other.reminderOffered == reminderOffered;

  @override
  int get hashCode => Object.hash(
        themeChoice,
        localeCode,
        timingAssist,
        soundOn,
        musicOn,
        hapticsOn,
        commentaryOn,
        remindersOn,
        reminderMinuteOfDay,
        onboardingDone,
        listHash(trainingDone),
        dailyRestoredOn,
        ratingAsks,
        lastRatingAsk,
        reminderOffered,
      );
}
