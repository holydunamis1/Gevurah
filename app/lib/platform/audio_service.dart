import 'dart:async';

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

/// Test-only (`--dart-define=NO_AUDIO=true`): runs the game with no sound engine,
/// to tell whether a freeze comes from the audio library.
const bool _noAudio = bool.fromEnvironment('NO_AUDIO');

class _SilentDriver implements AudioDriver {
  @override
  Future<void> load(List<String> paths) async {}

  @override
  Future<void> play(String path, double volume) async {}

  @override
  Future<void> startLoop(String path, double volume) async {}

  @override
  Future<void> stopLoop() async {}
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
  ///
  /// Every ready player is a native sound-pool player, and loading dozens at once
  /// made the platform audio service stall (the app stopped responding and the
  /// loads timed out). So only the sounds that really overlap (punches, hits,
  /// tells) get two players, the rest one, and they load a few at a time.
  static const Set<String> _overlapping = <String>{'punch', 'hit', 'hit2', 'hit3', 'hit_taken', 'tell', 'tell_heavy', 'guard', 'slip', 'grunt', 'count'};
  static const int _batch = 4;
  static const Duration _loadTimeout = Duration(seconds: 10);
  final Map<String, _Voice> _voices = <String, _Voice>{};
  final Set<String> _loading = <String>{};

  int _voicesFor(String path) {
    final String name = path.split('/').last.split('.').first;
    return _overlapping.contains(name) ? 2 : 1;
  }

  // Loads after start-up (the late sounds) go one at a time with a short gap, so
  // the knockout never asks the platform audio engine for a dozen players at once.
  Future<void> _queue = Future<void>.value();

  Future<void> _loadLater(String path) {
    final Future<void> next = _queue.then((_) async {
      if (_voices.containsKey(path)) return;
      await _loadOne(path);
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _loadOne(String path) async {
    try {
      if (path.contains('music')) {
        await _prepareMusic(path);
      } else {
        final AudioContext context = AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
        final List<AudioPlayer> players = <AudioPlayer>[];
        for (int i = 0; i < _voicesFor(path); i++) {
          final AudioPlayer player = AudioPlayer()..audioCache = FlameAudio.audioCache;
          await player.setPlayerMode(PlayerMode.lowLatency).timeout(_loadTimeout);
          await player.setAudioContext(context).timeout(_loadTimeout);
          await player.setReleaseMode(ReleaseMode.stop).timeout(_loadTimeout);
          await player.setSource(AssetSource(path)).timeout(_loadTimeout);
          players.add(player);
        }
        _voices[path] = _Voice(players);
      }
    } on Object catch (e) {
      debugPrint('GevurahAudio: could not load $path: $e');
    }
  }

  @override
  Future<void> load(List<String> paths) async {
    // A few at a time; one that fails or stalls does not stop the others.
    final List<String> todo = paths.where((String p) => !_voices.containsKey(p)).toList();
    if (_voices.isNotEmpty) {
      for (final String p in todo) {
        unawaited(_loadLater(p));
      }
      return;
    }
    for (int i = 0; i < todo.length; i += _batch) {
      await Future.wait<void>(todo.skip(i).take(_batch).map(_loadOne));
    }
  }

  @override
  Future<void> play(String path, double volume) async {
    final _Voice? voice = _voices[path];
    if (voice != null) {
      final AudioPlayer player = voice.next();
      await player.setVolume(volume);
      await player.resume();
    } else if (!path.contains('music') && !_loading.contains(path)) {
      // Not loaded yet: load it now in the background (this first play is
      // skipped; the media-player fallback is what crashed the app natively).
      _loading.add(path);
      unawaited(_loadLater(path).whenComplete(() => _loading.remove(path)));
    }
  }

  /// The music is one player, prepared ahead of the fight (loaded, set to loop) and then only
  /// resumed and paused, so it starts at once and a stop is a plain pause. (The background-music
  /// helper loaded the file at the first start, a few seconds into the bout.)
  AudioPlayer? _music;
  String? _musicPath;
  Future<void>? _musicReady;

  Future<void> _prepareMusic(String path) {
    return _musicReady ??= () async {
      try {
        final AudioPlayer player = AudioPlayer()..audioCache = FlameAudio.audioCache;
        await player.setReleaseMode(ReleaseMode.loop).timeout(_loadTimeout);
        await player.setSource(AssetSource(path)).timeout(_loadTimeout);
        _music = player;
        _musicPath = path;
      } on Object {
        _musicReady = null;
        rethrow;
      }
    }();
  }

  /// A stop that arrives while the music is still being prepared must win.
  int _loopToken = 0;

  @override
  Future<void> startLoop(String path, double volume) async {
    final int token = ++_loopToken;
    await _prepareMusic(path);
    final AudioPlayer? player = _music;
    if (player == null || _musicPath != path || token != _loopToken) {
      return;
    }
    await player.setVolume(volume);
    await player.seek(Duration.zero);
    await player.resume();
    if (token != _loopToken) {
      await player.pause();
    }
  }

  @override
  Future<void> stopLoop() async {
    _loopToken++;
    // Silent first, then paused: if the pause were ever ignored the music still could not be heard.
    await _music?.setVolume(0);
    await _music?.pause();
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
      : _driver = driver ?? (_noAudio ? _SilentDriver() : FlameAudioDriver());

  final AudioDriver _driver;
  final LogPort? log;
  final String basePath;
  final String extension;

  bool _muted = false;
  bool _suspended = false;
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
    if (_muted || _suspended) {
      return;
    }
    await _safe('play $id', () => _driver.play(_path(id), volume.clamp(0.0, 1.0)));
  }

  @override
  Future<void> startLoop(String id, {double volume = 0.5}) async {
    if (_muted || _suspended) {
      return;
    }
    await _safe('loop $id', () => _driver.startLoop(_path(id), volume.clamp(0.0, 1.0)));
  }

  @override
  Future<void> stopLoop() => _safe('stop loop', _driver.stopLoop);

  @override
  void setSuspended(bool suspended) {
    _suspended = suspended;
    if (suspended) {
      _safe('stop loop', _driver.stopLoop);
    }
  }

  @override
  void setMuted(bool muted) {
    _muted = muted;
    if (muted) {
      _safe('stop loop', _driver.stopLoop);
    }
  }
}
