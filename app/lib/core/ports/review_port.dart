/// The store's own rating prompt and listing. Collects no data.
abstract class ReviewPort {
  /// Whether the store's in-app prompt can be shown on this device.
  Future<bool> isAvailable();

  /// Asks the store to show its rating prompt (the store may still decline to show it).
  Future<void> requestReview();

  /// Opens the game's page in the store.
  Future<void> openStoreListing();
}
