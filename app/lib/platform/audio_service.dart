import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

import '../core/ports/audio_port.dart';
import '../core/ports/log_port.dart';

/// The calls the service needs from an audio engine.
abstract class AudioDriver {
  Future<void> load(List<String> paths);

  Future<void> play(String path, double volume);

  Future<void> startLoop(String path, double volume);

  Future<void> stopLoop();
}

/// flame_audio underneath. Assets are addressed by their full path.
class FlameAudioDriver implements AudioDriver {
  FlameAudioDriver() {
    FlameAudio.audioCache.prefix = '';
  }

  /// Short effects play from a few ready players per sound, taken in turn, so a
  /// tap or a hit has no start-up delay and overlapping sounds do not cut each
  /// other off. They use the low-latency engine (a sound pool): the audio
  /// library's pool of media players crashed the app from a native callback when
  /// the platform player was in an error state. The long music file is only
  /// cached and plays through the background-music player.
  static const int _voicesPerSound = 3;
  final Map<String, _Voice> _voices = <String, _Voice>{};

  @override
  Future<void> load(List<String> paths) async {
    // All at once, and one that fails does not stop the others.
    await Future.wait<void>(paths.where((String p) => !_voices.containsKey(p)).map((String path) async {
      try {
        if (path.contains('music')) {
          await FlameAudio.audioCache.load(path);
        } else {
          final AudioContext context = AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
          final List<AudioPlayer> players = <AudioPlayer>[];
          for (int i = 0; i < _voicesPerSound; i++) {
            final AudioPlayer player = AudioPlayer()..audioCache = FlameAudio.audioCache;
            await player.setPlayerMode(PlayerMode.lowLatency);
            await player.setAudioContext(context);
            await player.setReleaseMode(ReleaseMode.stop);
            await player.setSource(AssetSource(path));
            players.add(player);
          }
          _voices[path] = _Voice(players);
        }
      } on Object catch (e) {
        debugPrint('GevurahAudio: could not load $path: $e');
      }
    }));
  }

  @override
  Future<void> play(String path, double volume) async {
    final _Voice? voice = _voices[path];
    if (voice != null) {
      final AudioPlayer player = voice.next();
      await player.setVolume(volume);
      await player.resume();
    } else {
      await FlameAudio.play(path, volume: volume);
    }
  }

  @override
  Future<void> startLoop(String path, double volume) async {
    await FlameAudio.bgm.play(path, volume: volume);
  }

  @override
  Future<void> stopLoop() async {
    await FlameAudio.bgm.stop();
  }
}

class _Voice {
  _Voice(this.players);

  final List<AudioPlayer> players;
  int _turn = 0;

  AudioPlayer next() => players[_turn++ % players.length];
}

/// Effects and one menu loop. A missing file or a failing engine is logged
/// and ignored: sound is never worth a crash.
class AudioService implements AudioPort {
  AudioService({AudioDriver? driver, this.log, this.basePath = 'assets/audio/', this.extension = '.wav'})
      : _driver = driver ?? FlameAudioDriver();

  final AudioDriver _driver;
  final LogPort? log;
  final String basePath;
  final String extension;

  bool _muted = false;
  final Set<String> _loaded = <String>{};

  String _path(String id) => '$basePath$id$extension';

  Future<bool> _safe(String what, Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on Object catch (e) {
      debugPrint('GevurahAudio: $what failed: $e');
      log?.log(LogLevel.warning, 'Audio $what failed', error: e);
      return false;
    }
  }

  @override
  Future<void> preload(List<String> ids) async {
    final List<String> fresh = ids.where((String id) => !_loaded.contains(id)).toList();
    if (fresh.isEmpty) {
      return;
    }
    _loaded.addAll(fresh);
    final bool ok = await _safe('preload', () => _driver.load(fresh.map(_path).toList()));
    if (!ok) {
      _loaded.removeAll(fresh);
    }
  }

  @override
  Future<void> play(String id, {double volume = 1}) async {
    if (_muted) {
      return;
    }
    await _safe('play $id', () => _driver.play(_path(id), volume.clamp(0.0, 1.0)));
  }

  @override
  Future<void> startLoop(String id, {double volume = 0.5}) async {
    if (_muted) {
      return;
    }
    await _safe('loop $id', () => _driver.startLoop(_path(id), volume.clamp(0.0, 1.0)));
  }

  @override
  Future<void> stopLoop() => _safe('stop loop', _driver.stopLoop);

  @override
  void setMuted(bool muted) {
    _muted = muted;
    if (muted) {
      _safe('stop loop', _driver.stopLoop);
    }
  }
}
