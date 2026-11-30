import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/core/config/remote_flags.dart';
import 'package:gevurah/core/ports/consent_port.dart';
import 'package:gevurah/core/verses/verse_repository.dart';
import 'package:gevurah/providers/app_providers.dart';

import '../fakes/fakes.dart';
import '../screens/screens_test.dart' show fromDisk;

/// Consent, billing and flags that never answer: a very bad network.
class _Hanging extends FakeConsent {
  _Hanging() : super(const ConsentState(canRequestAds: true, privacyOptionsRequired: false));

  final Completer<ConsentState> never = Completer<ConsentState>();

  @override
  Future<ConsentState> refresh() => never.future;
}

void main() {
  test('the first screen needs only the saved files: consent, billing, flags and ads never hold it up', () async {
    final Completer<RemoteFlags> flags = Completer<RemoteFlags>();
    final FakeAds ads = FakeAds();
    final AppProviders app = AppProviders.create(
      storage: FakeStorage(),
      clock: FakeClock(DateTime(2026, 11, 22, 9)),
      billing: FakeBilling(),
      consent: _Hanging(),
      ads: ads,
      notifications: FakeNotifications(),
      verseRepository: VerseRepository(fromDisk),
      fetchFlags: () => flags.future,
      deviceLanguages: <String>['en'],
      haptics: FakeHaptics(),
      audio: FakeAudio(),
    );
    bool firstScreenReady = false;
    await app.startUpFirstScreen().then((_) => firstScreenReady = true);
    expect(firstScreenReady, isTrue);
    final Future<void> background = app.startUpBackground();
    bool backgroundDone = false;
    unawaited(background.then((_) => backgroundDone = true));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(backgroundDone, isFalse, reason: 'consent has not answered, so nothing else started');
    expect(ads.initialized, isFalse, reason: 'no ad request before consent');
  });
}
