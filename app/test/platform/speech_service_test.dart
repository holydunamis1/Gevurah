import 'package:flutter_test/flutter_test.dart';
import 'package:gevurah/platform/speech_service.dart';

class _FakeSpeechDriver implements SpeechDriver {
  final List<String> spoken = <String>[];
  final List<String> asked = <String>[];
  int stops = 0;
  bool available = true;
  bool fail = false;

  @override
  Future<bool> isLanguageAvailable(String languageTag) async {
    asked.add(languageTag);
    return available;
  }

  @override
  Future<void> speak(String text, String languageTag) async {
    if (fail) {
      throw StateError('engine missing');
    }
    spoken.add('$languageTag:$text');
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

void main() {
  group('SpeechService', () {
    test('speaks when the phone has a voice for the language, and remembers the answer', () async {
      final _FakeSpeechDriver d = _FakeSpeechDriver();
      final SpeechService s = SpeechService(driver: d);
      expect(await s.speak('Down!', 'en-US'), isTrue);
      expect(await s.speak('Up!', 'en-US'), isTrue);
      expect(d.spoken, <String>['en-US:Down!', 'en-US:Up!']);
      expect(d.asked, <String>['en-US']);
    });

    test('says nothing when there is no voice for the language', () async {
      final _FakeSpeechDriver d = _FakeSpeechDriver()..available = false;
      expect(await SpeechService(driver: d).speak('Down!', 'he-IL'), isFalse);
      expect(d.spoken, isEmpty);
    });

    test('says nothing and does not throw when the engine fails', () async {
      final _FakeSpeechDriver d = _FakeSpeechDriver()..fail = true;
      expect(await SpeechService(driver: d).speak('Down!', 'en-US'), isFalse);
    });

    test('switched off, it is silent and stops the current line', () async {
      final _FakeSpeechDriver d = _FakeSpeechDriver();
      final SpeechService s = SpeechService(driver: d)..setEnabled(false);
      expect(await s.speak('Down!', 'en-US'), isFalse);
      expect(d.spoken, isEmpty);
      expect(d.stops, greaterThan(0));
    });
  });
}
