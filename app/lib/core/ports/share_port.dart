/// The phone's own share sheet. Collects no data.
abstract class SharePort {
  Future<void> shareText(String text);
}
