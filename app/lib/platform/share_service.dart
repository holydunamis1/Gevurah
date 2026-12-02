import 'package:share_plus/share_plus.dart';

import '../core/ports/share_port.dart';

/// Opens the phone's share sheet with a line of text.
class ShareService implements SharePort {
  @override
  Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }
}
