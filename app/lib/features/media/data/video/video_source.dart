import 'dart:io';

import 'package:file_selector/file_selector.dart' show openFile;
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../domain/image_processor.dart';
import '../../domain/processed_image.dart';
import '../../domain/processing_cancellation.dart';
import '../../domain/video_edit.dart';
import 'video_artwork.dart';
import 'video_conversion.dart';
import 'video_conversion_native.dart'
    if (dart.library.js_interop) 'video_conversion_web.dart';

export 'video_conversion.dart' show ClipEdit, maxClipBytes;
export 'video_conversion_native.dart'
    if (dart.library.js_interop) 'video_conversion_web.dart'
    show withVideoPreview, extractCaptionSegments, videoFilmstrip, videoFrameAt;

/// Opens the video editor on the picked clip at `path`: the project to post
/// it with, or null to cancel the pick.
typedef ChooseVideoProject = Future<VideoProject?> Function(String path);

/// What the editor returns when its ✕ keeps a just-picked clip as it was
/// picked (X attaches it unedited). Compared by identity.
const uneditedVideo = VideoProject(
  range: (start: Duration.zero, end: Duration.zero, muted: false),
);

/// Whether [file] can still be read. On the web a picked file is a blob URL
/// that lives as long as the page.
Future<bool> videoFileExists(XFile file) async {
  if (kIsWeb) return true;
  return file.path.isNotEmpty && await File(file.path).exists();
}

VideoPlayerController pickedVideoController(String path) => kIsWeb
    ? VideoPlayerController.networkUrl(Uri.parse(path))
    : VideoPlayerController.file(File(path));

/// The platform side of attaching one video, as the composer's cubit uses
/// it: choosing the file, keeping a copy of it while the post is written,
/// and encoding it. Tests replace it.
class PostVideoPipeline {
  const PostVideoPipeline();

  /// Lets the user choose one video (the gallery, or files); null when they
  /// choose none.
  Future<XFile?> choose({required bool fromFiles}) => fromFiles
      ? openFile()
      : ImagePicker().pickVideo(source: ImageSource.gallery);

  /// A copy of [picked] the app owns until [release]: a picker's cache can be
  /// cleaned while the post is still being written, and every edit
  /// re-encodes the original. On the web, [picked] itself (a blob URL that
  /// lives as long as the page).
  Future<XFile> keep(XFile picked) => keepPickedVideo(picked);

  /// Deletes a copy made by [keep].
  Future<void> release(XFile kept) => releasePickedVideo(kept);

  Future<bool> exists(XFile file) => videoFileExists(file);

  /// See [renderPostVideo].
  Future<ProcessedImage> render(
    XFile file,
    VideoProject? project,
    ImageProcessor processor,
    ProcessingCancellation cancellation,
  ) => renderPostVideo(file, project, processor, cancellation);

  /// See [editPostVideo].
  Future<ProcessedImage> edit(
    ProcessedImage source,
    VideoProject project,
    ImageProcessor processor,
    ProcessingCancellation cancellation,
  ) => editPostVideo(source, project, processor, cancellation);
}

/// Refuses a picked source the platform cannot transcode. Native encodes the
/// file from disk, so its size is no limit here; the encoded clip is checked
/// after encoding. The web build holds the source in memory, so it keeps
/// [maxWebSourceBytes].
Future<void> checkPickedSourceSize(XFile file) async {
  if (kIsWeb && await file.length() > maxWebSourceBytes) {
    throw const FormatException('Choose a video up to 96 MiB.');
  }
}

/// Encodes [file] once with every edit of [project] (unedited when null).
/// [frame] is the size [file] is displayed at when already known; otherwise
/// it is probed, and only when something is drawn over the frames.
Future<ProcessedImage> renderPostVideo(
  XFile file,
  VideoProject? project,
  ImageProcessor processor,
  ProcessingCancellation cancellation, {
  ({int width, int height})? frame,
}) async {
  if (project == null) {
    return preparePostVideo(file, processor, cancellation);
  }
  final edit = project.range;
  if (edit.start < Duration.zero ||
      edit.end <= edit.start ||
      edit.end - edit.start > const Duration(minutes: 5)) {
    throw const FormatException('Choose a valid video range up to 5 minutes.');
  }
  var layers = const <VideoLayer>[];
  if (project.hasLayers) {
    final size = frame ?? await probeClipFrame(file);
    if (size == null) {
      throw const FormatException('Could not read this video. Try another.');
    }
    final posted = postedVideoFrame(size.width, size.height);
    layers = await cancellation.guard(
      renderVideoLayers(project, posted.width, posted.height),
    );
  }
  final latestFrame = edit.end - const Duration(milliseconds: 120);
  final cover = project.coverFrame?.clampBetween(
    edit.start,
    latestFrame < edit.start ? edit.start : latestFrame,
  );
  return preparePostVideo(
    file,
    processor,
    cancellation,
    edit: ClipEdit(
      start: edit.start,
      length: edit.end - edit.start,
      muted: edit.muted,
    ),
    layers: layers,
    coverAt: cover == null ? null : cover - edit.start,
    coverImage: project.coverImage,
    videoLabels: project.labels,
  );
}

Future<ProcessedImage> preparePostVideo(
  XFile file,
  ImageProcessor processor,
  ProcessingCancellation cancellation, {
  ClipEdit edit = const ClipEdit(),
  List<VideoLayer> layers = const [],
  Duration? coverAt,
  Uint8List? coverImage,
  int videoLabels = 0,
}) async {
  cancellation.throwIfCancelled();
  await checkPickedSourceSize(file);
  final clip = await convertClip(
    file,
    cancellation,
    edit: edit,
    layers: layers,
    coverAt: coverAt,
  );
  final size = clipDimensions(clip.metadata);
  if (clip.video.length > maxClipBytes) {
    throw const FormatException(clipTooLargeMessage);
  }
  final poster = coverImage == null
      ? clip.poster
      : await renderVideoCover(coverImage, size.width, size.height);
  final preview = await processor.process(
    poster,
    ImagePurpose.post,
    cancellation: cancellation,
  );
  return ProcessedImage(
    fullBytes: clip.video,
    thumbBytes: preview.thumbBytes,
    width: size.width,
    height: size.height,
    fullMd5: clip.fullMd5,
    thumbMd5: preview.thumbMd5,
    blurhash: preview.blurhash,
    contentType: kVideoContentType,
    thumbContentType: preview.contentType,
    videoLabels: videoLabels,
  );
}

/// Edits a clip that has no original file (restored from a draft): the
/// posted clip [source] is re-encoded with [project].
Future<ProcessedImage> editPostVideo(
  ProcessedImage source,
  VideoProject project,
  ImageProcessor processor,
  ProcessingCancellation cancellation,
) async {
  late final ProcessedImage result;
  await withVideoPreview(source.fullBytes, (path) async {
    result = await renderPostVideo(
      XFile(path, length: source.fullBytes.length, mimeType: kVideoContentType),
      project,
      processor,
      cancellation,
      frame: (width: source.width, height: source.height),
    );
  });
  return result;
}

extension on Duration {
  Duration clampBetween(Duration min, Duration max) {
    if (this < min) return min;
    if (this > max) return max;
    return this;
  }
}
