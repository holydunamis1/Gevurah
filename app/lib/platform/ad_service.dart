import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/config/app_config.dart';
import '../core/ports/ads_port.dart';
import '../core/ports/clock_port.dart';
import '../core/ports/log_port.dart';
import 'ad_unit_ids.dart';

/// The calls the service needs from the ad SDK.
abstract class AdsDriver {
  Future<void> initialize();

  /// True when an interstitial loaded.
  Future<bool> loadInterstitial(String unitId);

  /// True when the ad was shown and closed.
  Future<bool> showInterstitial();

  Future<bool> loadRewarded(String unitId);

  /// True when the player earned the reward.
  Future<bool> showRewarded();
}

class GoogleAdsDriver implements AdsDriver {
  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;

  @override
  Future<void> initialize() async {
    await MobileAds.instance.initialize();
  }

  @override
  Future<bool> loadInterstitial(String unitId) {
    final Completer<bool> done = Completer<bool>();
    InterstitialAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (InterstitialAd ad) {
          _interstitial = ad;
          done.complete(true);
        },
        onAdFailedToLoad: (LoadAdError error) => done.complete(false),
      ),
    );
    return done.future;
  }

  @override
  Future<bool> showInterstitial() {
    final InterstitialAd? ad = _interstitial;
    _interstitial = null;
    if (ad == null) {
      return Future<bool>.value(false);
    }
    final Completer<bool> done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: (InterstitialAd a) {
        a.dispose();
        done.complete(true);
      },
      onAdFailedToShowFullScreenContent: (InterstitialAd a, AdError error) {
        a.dispose();
        done.complete(false);
      },
    );
    ad.show();
    return done.future;
  }

  @override
  Future<bool> loadRewarded(String unitId) {
    final Completer<bool> done = Completer<bool>();
    RewardedAd.load(
      adUnitId: unitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (RewardedAd ad) {
          _rewarded = ad;
          done.complete(true);
        },
        onAdFailedToLoad: (LoadAdError error) => done.complete(false),
      ),
    );
    return done.future;
  }

  @override
  Future<bool> showRewarded() {
    final RewardedAd? ad = _rewarded;
    _rewarded = null;
    if (ad == null) {
      return Future<bool>.value(false);
    }
    final Completer<bool> done = Completer<bool>();
    bool earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (RewardedAd a) {
        a.dispose();
        done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (RewardedAd a, AdError error) {
        a.dispose();
        done.complete(false);
      },
    );
    ad.show(onUserEarnedReward: (AdWithoutView view, RewardItem reward) => earned = true);
    return done.future;
  }
}

/// Interstitial and rewarded ads. Nothing starts until consent allows it. An
/// interstitial also needs ads not removed and the 5-minute gap; a rewarded
/// ad stays available after Remove Ads. Any failure only means no ad.
class AdService implements AdsPort {
  AdService({
    required this.driver,
    required this.unitIds,
    required this.canRequestAds,
    required this.adsRemoved,
    this.clock = const SystemClock(),
    this.log,
    this.gap = AppConfig.interstitialGap,
    this.firstSession = false,
    this.lastInterstitial,
    this.onInterstitialShown,
  });

  final AdsDriver driver;
  final AdUnitIds unitIds;

  /// Reads the consent gate and the Remove Ads entitlement at the moment of use.
  final bool Function() canRequestAds;
  final bool Function() adsRemoved;
  final ClockPort clock;
  final LogPort? log;
  final Duration gap;

  /// The very first session shows no interstitial (rewarded ads, the player's choice, stay available).
  final bool firstSession;

  /// Called with the time each interstitial is shown, so the caller can keep it
  /// across restarts (the gap is 5 minutes from the last one, however the app is closed).
  final void Function(DateTime shownAt)? onInterstitialShown;

  /// When the last interstitial was shown (restored from storage at launch).
  DateTime? lastInterstitial;
  bool _initialized = false;
  bool _interstitialReady = false;
  bool _rewardedReady = false;
  DateTime? _interstitialLoadedAt;
  DateTime? _rewardedLoadedAt;
  int _interstitialFails = 0;
  int _rewardedFails = 0;
  bool _interstitialLoading = false;
  bool _rewardedLoading = false;
  DateTime? _interstitialRetryAt;
  DateTime? _rewardedRetryAt;

  /// The ad SDK drops a loaded ad after an hour; an older one is not offered.
  static const Duration adLife = Duration(minutes: 50);

  /// After a failed load the next attempt waits 20 s, then 60 s, then 3 min, so a screen asking
  /// every second cannot hammer the SDK. One load at a time.
  static const List<Duration> retryAfter = <Duration>[Duration(seconds: 20), Duration(seconds: 60), Duration(minutes: 3)];

  Duration _cooldown(int fails) => retryAfter[(fails - 1).clamp(0, retryAfter.length - 1)];

  bool _fresh(DateTime? at) => at != null && clock.now().difference(at) < adLife;

  @override
  Future<void> initialize() async {
    if (_initialized || !canRequestAds()) {
      return;
    }
    try {
      await driver.initialize();
      _initialized = true;
    } on Object catch (e) {
      log?.log(LogLevel.warning, 'Ad SDK failed to start', error: e);
    }
  }

  bool get _interstitialAllowed => canRequestAds() && !adsRemoved() && !firstSession;

  @override
  bool get interstitialReady => _interstitialReady && _fresh(_interstitialLoadedAt);

  @override
  bool get rewardedReady => _rewardedReady && _fresh(_rewardedLoadedAt);

  @override
  Future<void> loadInterstitial() async {
    if (!_interstitialAllowed) {
      return;
    }
    if (_interstitialLoading || (_interstitialRetryAt != null && clock.now().isBefore(_interstitialRetryAt!))) {
      return;
    }
    await initialize();
    if (!_initialized) {
      return;
    }
    _interstitialLoading = true;
    try {
      _interstitialReady = await driver.loadInterstitial(unitIds.interstitial);
      if (_interstitialReady) {
        _interstitialLoadedAt = clock.now();
        _interstitialFails = 0;
        _interstitialRetryAt = null;
      } else {
        _interstitialRetryAt = clock.now().add(_cooldown(++_interstitialFails));
      }
    } on Object catch (e) {
      _interstitialReady = false;
      _interstitialRetryAt = clock.now().add(_cooldown(++_interstitialFails));
      log?.log(LogLevel.warning, 'Interstitial failed to load', error: e);
    } finally {
      _interstitialLoading = false;
    }
  }

  @override
  Future<bool> showInterstitial() async {
    if (!interstitialReady || !_interstitialAllowed) {
      return false;
    }
    final DateTime now = clock.now();
    final DateTime? last = lastInterstitial;
    if (last != null && now.difference(last) < gap) {
      return false;
    }
    _interstitialReady = false;
    try {
      final bool shown = await driver.showInterstitial();
      if (shown) {
        lastInterstitial = clock.now();
        onInterstitialShown?.call(lastInterstitial!);
      }
      return shown;
    } on Object catch (e) {
      log?.log(LogLevel.warning, 'Interstitial failed to show', error: e);
      return false;
    }
  }

  @override
  Future<void> loadRewarded() async {
    if (!canRequestAds()) {
      return;
    }
    if (_rewardedLoading || (_rewardedRetryAt != null && clock.now().isBefore(_rewardedRetryAt!))) {
      return;
    }
    await initialize();
    if (!_initialized) {
      return;
    }
    _rewardedLoading = true;
    try {
      _rewardedReady = await driver.loadRewarded(unitIds.rewarded);
      if (_rewardedReady) {
        _rewardedLoadedAt = clock.now();
        _rewardedFails = 0;
        _rewardedRetryAt = null;
      } else {
        _rewardedRetryAt = clock.now().add(_cooldown(++_rewardedFails));
      }
    } on Object catch (e) {
      _rewardedReady = false;
      _rewardedRetryAt = clock.now().add(_cooldown(++_rewardedFails));
      log?.log(LogLevel.warning, 'Rewarded ad failed to load', error: e);
    } finally {
      _rewardedLoading = false;
    }
  }

  @override
  Future<bool> showRewarded() {
    final RewardedAd? ad = _rewarded;
    _rewarded = null;
    if (ad == null) {
      return Future<bool>.value(false);
    }
    final Completer<bool> done = Completer<bool>();
    bool earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (RewardedAd a) {
        a.dispose();
        done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (RewardedAd a, AdError error) {
        a.dispose();
        done.complete(false);
      },
    );
    ad.show(onUserEarnedReward: (AdWithoutView view, RewardItem reward) => earned = true);
    return done.future;
  }
}

/// Interstitial and rewarded ads. Nothing starts until consent allows it. An
/// interstitial also needs ads not removed and the 5-minute gap; a rewarded
/// ad stays available after Remove Ads. Any failure only means no ad.
class AdService implements AdsPort {
  AdService({
    required this.driver,
    required this.unitIds,
    required this.canRequestAds,
    required this.adsRemoved,
    this.clock = const SystemClock(),
    this.log,
    this.gap = AppConfig.interstitialGap,
    this.firstSession = false,
    this.lastInterstitial,
    this.onInterstitialShown,
  });

  final AdsDriver driver;
  final AdUnitIds unitIds;

  /// Reads the consent gate and the Remove Ads entitlement at the moment of use.
  final bool Function() canRequestAds;
  final bool Function() adsRemoved;
  final ClockPort clock;
  final LogPort? log;
  final Duration gap;

  /// The very first session shows no interstitial (rewarded ads, the player's choice, stay available).
  final bool firstSession;

  /// Called with the time each interstitial is shown, so the caller can keep it
  /// across restarts (the gap is 5 minutes from the last one, however the app is closed).
  final void Function(DateTime shownAt)? onInterstitialShown;

  /// When the last interstitial was shown (restored from storage at launch).
  DateTime? lastInterstitial;
  bool _initialized = false;
  bool _interstitialReady = false;
  bool _rewardedReady = false;
  DateTime? _interstitialLoadedAt;
  DateTime? _rewardedLoadedAt;
  int _interstitialFails = 0;
  int _rewardedFails = 0;
  bool _interstitialLoading = false;
  bool _rewardedLoading = false;
  DateTime? _interstitialRetryAt;
  DateTime? _rewardedRetryAt;

  /// The ad SDK drops a loaded ad after an hour; an older one is not offered.
  static const Duration adLife = Duration(minutes: 50);

  /// After a failed load the next attempt waits 20 s, then 60 s, then 3 min, so a screen asking
  /// every second cannot hammer the SDK. One load at a time.
  static const List<Duration> retryAfter = <Duration>[Duration(seconds: 20), Duration(seconds: 60), Duration(minutes: 3)];

  Duration _cooldown(int fails) => retryAfter[(fails - 1).clamp(0, retryAfter.length - 1)];

  bool _fresh(DateTime? at) => at != null && clock.now().difference(at) < adLife;

  @override
  Future<void> initialize() async {
    if (_initialized || !canRequestAds()) {
      return;
    }
    try {
      await driver.initialize();
      _initialized = true;
    } on Object catch (e) {
      log?.log(LogLevel.warning, 'Ad SDK failed to start', error: e);
    }
  }

  bool get _interstitialAllowed => canRequestAds() && !adsRemoved() && !firstSession;

  @override
  bool get interstitialReady => _interstitialReady && _fresh(_interstitialLoadedAt);

  @override
  bool get rewardedReady => _rewardedReady && _fresh(_rewardedLoadedAt);

  @override
  Future<void> loadInterstitial() async {
    if (!_interstitialAllowed) {
      return;
    }
    if (_interstitialLoading || (_interstitialRetryAt != null && clock.now().isBefore(_interstitialRetryAt!))) {
      return;
    }
    await initialize();
    if (!_initialized) {
      return;
    }
    _interstitialLoading = true;
    try {
      _interstitialReady = await driver.loadInterstitial(unitIds.interstitial);
      if (_interstitialReady) {
        _interstitialLoadedAt = clock.now();
        _interstitialFails = 0;
        _interstitialRetryAt = null;
      } else {
        _interstitialRetryAt = clock.now().add(_cooldown(++_interstitialFails));
      }
    } on Object catch (e) {
      _interstitialReady = false;
      _interstitialRetryAt = clock.now().add(_cooldown(++_interstitialFails));
      log?.log(LogLevel.warning, 'Interstitial failed to load', error: e);
    } finally {
      _interstitialLoading = false;
    }
  }

  @override
  Future<bool> showInterstitial() async {
    if (!interstitialReady || !_interstitialAllowed) {
      return false;
    }
    final DateTime now = clock.now();
    final DateTime? last = lastInterstitial;
    if (last != null && now.difference(last) < gap) {
      return false;
    }
    _interstitialReady = false;
    try {
      final bool shown = await driver.showInterstitial();
      if (shown) {
        lastInterstitial = clock.now();
        onInterstitialShown?.call(lastInterstitial!);
      }
      return shown;
    } on Object catch (e) {
      log?.log(LogLevel.warning, 'Interstitial failed to show', error: e);
      return false;
    }
  }

  @override
  Future<void> loadRewarded() async {
    if (!canRequestAds()) {
      return;
    }
    if (_rewardedLoading || (_rewardedRetryAt != null && clock.now().isBefore(_rewardedRetryAt!))) {
      return;
    }
    await initialize();
    if (!_initialized) {
      return;
    }
    _rewardedLoading = true;
    try {
      _rewardedReady = await driver.loadRewarded(unitIds.rewarded);
      if (_rewardedReady) {
        _rewardedLoadedAt = clock.now();
        _rewardedFails = 0;
        _rewardedRetryAt = null;
      } else {
        _rewardedRetryAt = clock.now().add(_cooldown(++_rewardedFails));
      }
    } on Object catch (e) {
      _rewardedReady = false;
      _rewardedRetryAt = clock.now().add(_cooldown(++_rewardedFails));
      log?.log(LogLevel.warning, 'Rewarded ad failed to load', error: e);
    } finally {
      _rewardedLoading = false;
    }
  }

  void _retry(int failed, Future<void> Function() load) {
    if (failed >= retryAfter.length) {
      return;
    }
    unawaited(Future<void>.delayed(retryAfter[failed], () async {
      try {
        await load();
      } on Object {
        // No ad is not an error.
      }
    }));
  }

  @override
  Future<bool> showRewarded() async {
    if (!rewardedReady || !canRequestAds()) {
      return false;
    }
    _rewardedReady = false;
    try {
      return await driver.showRewarded();
    } on Object catch (e) {
      log?.log(LogLevel.warning, 'Rewarded ad failed to show', error: e);
      return false;
    }
  }
}
