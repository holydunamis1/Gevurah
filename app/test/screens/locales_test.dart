import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/l10n/app_localizations.dart';
import 'package:gevurah/screens/home_screen.dart';
import 'package:gevurah/screens/profile_screen.dart';
import 'package:gevurah/screens/settings_screen.dart';

import 'screens_test.dart' show Rigging, host, makeApp;

void main() {
  for (final Locale locale in AppLocalizations.supportedLocales) {
    final String code = locale.languageCode;
    final TextDirection dir = (code == 'ar' || code == 'he') ? TextDirection.rtl : TextDirection.ltr;

    testWidgets('home, settings and profile render in $code at large text without errors', (WidgetTester t) async {
      final Rigging r = await makeApp();
      final List<Widget Function()> screens = <Widget Function()>[
        () => HomeScreen(
              onContinue: (String id) {},
              onJourney: () {},
              onDaily: () {},
              onModes: () {},
              onCards: () {},
              onLibrary: () {},
              onSettings: () {},
              onProfile: () {},
              onBoss: (String id) {},
            ),
        () => SettingsScreen(
              onBack: () {},
              onAchievements: () {},
              onUpgrade: () {},
              onSupport: () {},
              onPrivacyPolicy: () {},
              onLicenses: () {},
              onBoosts: () {},
              onHowToPlay: () {},
            ),
        () => ProfileScreen(onBack: () {}),
      ];
      for (final Widget Function() build in screens) {
        await t.pumpWidget(host(r.app, build(), dir: dir, scale: 1.6, locale: locale));
        await t.pump();
        await t.pump();
        expect(t.takeException(), isNull, reason: '$code ${build().runtimeType}');
      }
    });
  }
}
