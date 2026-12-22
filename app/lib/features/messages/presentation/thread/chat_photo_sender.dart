import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../media/data/image/image_picker_service.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/processed_image.dart';
import '../../../media/domain/processing_cancellation.dart';
import '../../domain/chat_file_format.dart' show kMaxChatFileBytes;
import '../../domain/chat_files.dart';
import '../../domain/chat_images.dart';
import '../../domain/chat_media_sends.dart';
import '../../domain/chat_videos.dart';
import '../widgets/chat_image.dart' show ChatImageCopy;
import 'attach_menu.dart';

abstract final class ChatFileCopy {
  static const tooLarge = 'Files can be up to 25 MB.';
  static const empty = 'This file is empty.';
  static const failed = "Couldn't read this file. Try another one.";
  static const videoFailed = "Couldn't use this video. Try another one.";
  static const preparing = 'Preparing video…';
}

/// What the composer holds that goes with a photo: its text as the caption and
/// the message it replies to.
typedef PhotoWords = ({String caption, String replyTo});

/// The attach button of a composer: picks photos, prepares them on the device
/// (re-encoded, EXIF dropped), or a file as it is, and hands them to
/// [ChatMediaSends], which shows them in the thread and sends them.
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

  /// Asks which of [choices] to add and adds it, with the [words] of the
  /// composer; [taken] then empties it.
  Future<void> attach(
    BuildContext context,
    ChatScope scope,
    List<ChatAttachChoice> choices, {
    required PhotoWords Function() words,
    required void Function(PhotoWords words) taken,
  }) async {
    final choice = await chooseAttachment(context, choices);
    if (!context.mounted) return;
    return switch (choice) {
      null => null,
      ChatAttachChoice.photos => pick(
        context,
        scope,
        words: words,
        taken: taken,
      ),
      ChatAttachChoice.video => pickVideo(
        context,
        scope,
        words: words,
        taken: taken,
      ),
      ChatAttachChoice.file => pickFile(
        context,
        scope,
        words: words,
        taken: taken,
      ),
    };
  }

  ProcessingCancellation? _preparing;

  /// A video is being made ready to send, which takes a while: [cancel] stops
  /// it.
  bool get preparing => _preparing != null;

  void cancel() {
    _preparing?.cancel();
    _preparing = null;
    if (!_disposed) notifyListeners();
  }

  /// Adds one video to [scope], as [pick] does photos. It is prepared while the
  /// chat is open: leaving it stops that.
  Future<void> pickVideo(
    BuildContext context,
    ChatScope scope, {
    required PhotoWords Function() words,
    required void Function(PhotoWords words) taken,
  }) async {
    if (_busy) return;
    _set(busy: true, error: null);
    final picker = context.read<ChatVideoPicker>();
    final sends = context.read<ChatMediaSends>();
    final cancellation = ProcessingCancellation();
    String? error;
    try {
      final video = await picker.pick(
        cancellation,
        onPreparing: () {
          if (_disposed) return cancellation.cancel();
          _preparing = cancellation;
          notifyListeners();
        },
      );
      if (video != null && !_disposed && !cancellation.isCancelled) {
        final said = words();
        await sends.addVideo(
          scope,
          video,
          caption: said.caption,
          replyTo: said.replyTo,
        );
        if (!_disposed) taken(said);
      }
    } on ChatVideoException catch (e) {
      error = e.message;
    } on Object {
      error = ChatFileCopy.videoFailed;
    }
    _preparing = null;
    _set(busy: false, error: error);
  }

  /// Adds one file to [scope], as [pick] does photos.
  Future<void> pickFile(
    BuildContext context,
    ChatScope scope, {
    required PhotoWords Function() words,
    required void Function(PhotoWords words) taken,
  }) async {
    if (_busy) return;
    _set(busy: true, error: null);
    final picker = context.read<ChatFilePicker>();
    final sends = context.read<ChatMediaSends>();
    String? error;
    PickedChatFile? file;
    try {
      file = await picker.pick();
      if (file == null) {
        // Nothing picked, nothing to say.
      } else if (file.length <= 0) {
        error = ChatFileCopy.empty;
      } else if (file.length > kMaxChatFileBytes) {
        error = ChatFileCopy.tooLarge;
      } else {
        final said = _disposed ? (caption: '', replyTo: '') : words();
        await sends.addFile(
          scope,
          name: file.name,
          mimeType: file.mimeType,
          length: file.length,
          read: file.read,
          caption: said.caption,
          replyTo: said.replyTo,
        );
        if (!_disposed) taken(said);
      }
    } on Object {
      error = ChatFileCopy.failed;
    } finally {
      try {
        await file?.dispose();
      } on Object {
        // The system clears its cache some day.
      }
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
    _preparing?.cancel();
    super.dispose();
  }
}
