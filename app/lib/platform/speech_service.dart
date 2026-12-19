import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

import '../core/ports/log_port.dart';
import '../core/ports/speech_port.dart';

/// The calls the service needs from a text-to-speech engine.
abstract class SpeechDriver {
  Future<bool> isLanguageAvailable(String languageTag);

  Future<void> speak(String text, String languageTag);

  Future<void> stop();
}

/// flutter_tts underneath: the phone's own voices, no network, nothing bundled.
class FlutterTtsDriver implements SpeechDriver {
  FlutterTtsDriver() : _tts = FlutterTts();

  final FlutterTts _tts;
  String? _language;

  @override
  Future<bool> isLanguageAvailable(String languageTag) async {
    final dynamic r = await _tts.isLanguageAvailable(languageTag);
    return r == true || r == 1;
  }

  @override
  Future<void> speak(String text, String languageTag) async {
    if (_language != languageTag) {
      await _tts.setLanguage(languageTag);
      _language = languageTag;
    }
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(0.9);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

/// Speaks commentary lines. Every failure (no voice for the language, the engine
/// missing, a platform error) is swallowed and logged: commentary is an extra, and
/// the fight must never wait on it or break because of it.
class SpeechService implements SpeechPort {
  SpeechService({required SpeechDriver driver, LogPort? log})
      : _driver = driver,
        _log = log;

  final SpeechDriver _driver;
  final LogPort? _log;
  final Map<String, bool> _available = <String, bool>{};
  bool _enabled = true;

  @override
  void setEnabled(bool enabled) {
    _enabled = enabled;
    if (!enabled) {
      unawaited(stop());
    }
  }

  @override
  Future<bool> speak(String text, String languageTag) async {
    if (!_enabled) {
      return false;
    }
    try {
      final bool ok = _available[languageTag] ??= await _driver.isLanguageAvailable(languageTag);
      if (!ok) {
        return false;
      }
      await _driver.stop();
      await _driver.speak(text, languageTag);
      return true;
    } on Object catch (e) {
      _log?.log(LogLevel.warning, 'Speech failed', error: e);
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _driver.stop();
    } on Object catch (e) {
      _log?.log(LogLevel.warning, 'Speech stop failed', error: e);
    }
  }
}
