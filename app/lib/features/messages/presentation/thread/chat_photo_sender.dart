import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../media/data/image/image_picker_service.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/processed_image.dart';
import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../widgets/chat_image.dart' show ChatImageCopy;

/// What the composer holds that goes with a photo: its text as the caption and
/// the message it replies to.
typedef PhotoWords = ({String caption, String replyTo});

/// The photo button of a composer: picks photos, prepares them on the device
/// (re-encoded, EXIF dropped) and hands them to [ChatMediaSends], which shows
/// them in the thread and sends them.
class ChatPhotoSender extends ChangeNotifier {
  bool _busy = false;
  String? _error;
  bool _disposed = false;

  /// Photos are being picked or prepared.
  bool get busy => _busy;

  /// Why a photo was not taken, until the next try.
  String? get error => _error;

  /// Adds up to [kMaxPhotosAtOnce] photos to [scope], the first with the
  /// [words] of the composer; [taken] then empties it. A photo that cannot be
  /// used is said and does not hold up the others. Photos picked before the
  /// screen closed still go.
  Future<void> pick(
    BuildContext context,
    ChatScope scope, {
    required PhotoWords Function() words,
    required void Function(PhotoWords words) taken,
  }) async {
    if (_busy) return;
    _set(busy: true, error: null);
    final picker = context.read<ImagePickerService>();
    final processor = context.read<ImageProcessor>();
    final sends = context.read<ChatMediaSends>();
    String? error;
    try {
      var first = true;
      for (final bytes in await picker.pickImages(limit: kMaxPhotosAtOnce)) {
        final ProcessedImage image;
        try {
          image = await processor.process(bytes, ImagePurpose.chat);
        } on Object {
          error = ChatImageCopy.unsupported;
          continue;
        }
        final said = first && !_disposed ? words() : (caption: '', replyTo: '');
        await sends.add(
          scope,
          image,
          caption: said.caption,
          replyTo: said.replyTo,
        );
        if (first && !_disposed) taken(said);
        first = false;
      }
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
