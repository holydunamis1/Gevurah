/// Spoken commentary through the phone's own text-to-speech voices.
abstract class SpeechPort {
  /// Speaks [text] in [languageTag] (for example `en-US`). Returns false, and says
  /// nothing, when the phone has no voice for that language or speech failed.
  Future<bool> speak(String text, String languageTag);

  /// Cuts off whatever is being said.
  Future<void> stop();

  /// Turns speech on or off; off also stops the current line.
  void setEnabled(bool enabled);
}
