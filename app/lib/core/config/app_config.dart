/// Constants Ak supplies. Anything not yet known is empty and the code that
/// reads it does nothing until it is filled in.
abstract final class AppConfig {
  static const String supportEmail = 'stmakarios@gmail.com';

  /// The one non-consumable product, registered in both stores before release.
  static const String removeAdsProductId = 'remove_ads';

  /// The live website (Cloudflare). The privacy and support pages sit under it.
  static const String websiteUrl = 'https://gevurah.holydunamis1.workers.dev';

  static const String privacyUrl = '$websiteUrl/privacy';

  /// The app version, printed at the top of a diagnostic report. A test keeps it equal to pubspec.yaml.
  static const String appVersion = '0.1.0+1';

  /// The support page carries the support email; no other page does.
  static const String supportUrl = '$websiteUrl/support';

  /// The Play Store page, used for sharing. The App Store page needs the App
  /// Store ID, which is not known yet; until it is, iOS shares the website.
  static const String playStoreUrl = 'https://play.google.com/store/apps/details?id=com.zdmgold.gevurah';

  /// The Apple App Store ID (digits). Empty until Holy supplies it: the iOS
  /// "Rate the game" row stays hidden while it is empty.
  static const String appStoreId = '';

  static String shareLink({required bool android}) => android ? playStoreUrl : websiteUrl;

  /// Where flags.json lives (https only). Empty means no request is ever made.
  static const String flagsUrl = '';

  /// At most one interstitial in this time, counted from the last one or from app start.
  static const Duration interstitialGap = Duration(minutes: 5);
}
