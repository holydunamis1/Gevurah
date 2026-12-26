/// Sound effects and one menu loop. Ids name the bundled files.
abstract class AudioPort {
  Future<void> preload(List<String> ids);

  Future<void> play(String id, {double volume = 1});

  Future<void> startLoop(String id, {double volume = 0.5});

  Future<void> stopLoop();

  /// True while the app is not on screen: nothing may start, and the music is silenced.
  void setSuspended(bool suspended);

  /// Mutes every effect and the loop.
  void setMuted(bool muted);
}
