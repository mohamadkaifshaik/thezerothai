import 'package:flutter/widgets.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../domain/chat_images.dart' show ChatImageException, ChatScope;
import '../widgets/chat_image.dart' show ChatImageCopy, pickAndUploadChatImage;

/// The photo button of a composer: picks a photo, encrypts and uploads it, then
/// hands it to the chat. One photo at a time.
class ChatPhotoSender extends ChangeNotifier {
  bool _busy = false;
  String? _error;
  bool _disposed = false;

  /// A photo is being prepared, uploaded or sent.
  bool get busy => _busy;

  /// Why the last photo did not go, until the next try.
  String? get error => _error;

  /// Calls [send] with the uploaded photo, unless the person picked none or the
  /// screen closed meanwhile.
  Future<void> pick(
    BuildContext context,
    ChatScope scope,
    Future<void> Function(pb.MessageMedia media) send,
  ) async {
    if (_busy) return;
    _set(busy: true, error: null);
    String? error;
    try {
      final media = await pickAndUploadChatImage(context, scope);
      if (media != null && !_disposed) await send(media);
    } on ChatImageException catch (e) {
      error = e.message;
    } on Object {
      error = ChatImageCopy.failed;
    }
    _set(busy: false, error: error);
  }

  void _set({required bool busy, required String? error}) {
    if (_disposed) return;
    _busy = busy;
    _error = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
