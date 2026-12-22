import 'package:image_picker/image_picker.dart' show XFile;

import '../../../media/data/video/video_conversion.dart';
import '../../../media/data/video/video_conversion_native.dart'
    if (dart.library.js_interop) '../../../media/data/video/video_conversion_web.dart';
import '../../../media/data/video/video_source.dart'
    show PostVideoPipeline, checkPickedSourceSize;
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/processing_cancellation.dart';
import '../../domain/chat_file_format.dart';
import '../../domain/chat_videos.dart';
import '../files/picked_copy.dart';

typedef ConvertChatClip = Future<ConvertedClip> Function(
  XFile file,
  ProcessingCancellation cancellation, {
  ClipEdit edit,
});

/// [ChatVideoPicker] over the converter that posts use, at a size for a chat.
class DeviceChatVideoPicker implements ChatVideoPicker {
  DeviceChatVideoPicker({
    required ImageProcessor Function() processor,
    PostVideoPipeline pipeline = const PostVideoPipeline(),
    ConvertChatClip convert = convertClip,
  }) : _processor = processor,
       _pipeline = pipeline,
       _convert = convert;

  /// 720p at 1.8 Mbit/s: five minutes stay under [kMaxChatVideoBytes].
  static const edit = ClipEdit(maxEdge: 1280, videoBitrate: 1800000);

  final ImageProcessor Function() _processor;
  final PostVideoPipeline _pipeline;
  final ConvertChatClip _convert;

  @override
  Future<PreparedChatVideo?> pick(
    ProcessingCancellation cancellation, {
    void Function()? onPreparing,
  }) async {
    final file = await _pipeline.choose(fromFiles: false);
    if (file == null) return null;
    onPreparing?.call();
    try {
      await checkPickedSourceSize(file);
      final clip = await _convert(file, cancellation, edit: edit);
      final size = clipDimensions(clip.metadata);
      final still = await _processor().process(
        clip.poster,
        ImagePurpose.chat,
        cancellation: cancellation,
      );
      final prepared = PreparedChatVideo(
        video: clip.video,
        poster: clip.poster,
        width: size.width,
        height: size.height,
        duration: clipDuration(clip.metadata),
        blurhash: still.blurhash,
      );
      if (prepared.length > kMaxChatVideoBytes) {
        throw const ChatVideoException(clipTooLargeMessage);
      }
      return prepared;
    } on ImageProcessingCancelled {
      return null;
    } on FormatException catch (e) {
      throw ChatVideoException(e.message);
    } finally {
      await deletePickedCopy(file.path);
    }
  }
}
