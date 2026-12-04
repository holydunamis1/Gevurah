/// Ad unit ids. Until Ak supplies production ids only Google's sample ids are
/// used (they always serve test ads). Copied from AdMob's documentation:
/// developers.google.com/admob/android/test-ads and .../ios/test-ads.
class AdUnitIds {
  const AdUnitIds({required this.banner, required this.interstitial, required this.rewarded});

  /// Google's sample ids: anchored adaptive banner, interstitial, rewarded.
  static const AdUnitIds androidTest = AdUnitIds(
    banner: 'ca-app-pub-3940256099942544/9214589741',
    interstitial: 'ca-app-pub-3940256099942544/1033173712',
    rewarded: 'ca-app-pub-3940256099942544/5224354917',
  );

  static const AdUnitIds iosTest = AdUnitIds(
    banner: 'ca-app-pub-3940256099942544/2435281174',
    interstitial: 'ca-app-pub-3940256099942544/4411468910',
    rewarded: 'ca-app-pub-3940256099942544/1712485313',
  );

  final String banner;
  final String interstitial;
  final String rewarded;

  @override
  bool operator ==(Object other) => other is AdUnitIds && other.banner == banner && other.interstitial == interstitial && other.rewarded == rewarded;

  @override
  int get hashCode => Object.hash(banner, interstitial, rewarded);

  /// Production ids passed at build time with --dart-define=ADMOB_BANNER=...,
  /// ADMOB_INTERSTITIAL=... and ADMOB_REWARDED=... (one set per platform build).
  /// Null unless all three are given, so a build without them serves test ads.
  static AdUnitIds? fromDefines({String banner = _banner, String interstitial = _interstitial, String rewarded = _rewarded}) {
    if (banner.isEmpty || interstitial.isEmpty || rewarded.isEmpty) {
      return null;
    }
    return AdUnitIds(banner: banner, interstitial: interstitial, rewarded: rewarded);
  }

  static const String _banner = String.fromEnvironment('ADMOB_BANNER');
  static const String _interstitial = String.fromEnvironment('ADMOB_INTERSTITIAL');
  static const String _rewarded = String.fromEnvironment('ADMOB_REWARDED');

  /// Production ids when supplied for a release build, otherwise the samples.
  static AdUnitIds select({required bool android, bool release = false, AdUnitIds? production}) {
    if (release && production != null) {
      return production;
    }
    return android ? androidTest : iosTest;
  }
}
