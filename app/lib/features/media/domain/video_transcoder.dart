import '../data/video/video_conversion.dart';
import '../domain/processing_cancellation.dart';
import '../domain/video_edit.dart';

/// Probed display dimensions and duration of a local video clip.
typedef VideoProbeResult = ({int width, int height, double durationSeconds});

/// One PNG overlay image positioned on the video frame for an optional time range.
class VideoOverlaySpec {
  const VideoOverlaySpec({
    required this.path,
    required this.position,
    this.start,
    this.end,
  });

  final String path;
  final VideoTextPosition position;
  final Duration? start;
  final Duration? end;
}

/// Platform-decoupled native video transcoding, probing, poster extraction,
/// and caption audio extraction contract.
///
/// Android implements this via AndroidX Media3 Transformer, MediaMetadataRetriever,
/// and MediaCodec/MediaMuxer. iOS implements this via AVFoundation.
abstract class VideoTranscoder {
  /// Transcodes [inputPath] to an H.264/AAC MP4 at [outputPath] (max 1920px,
  /// <=30fps, faststart), applying trim, mute, and timed PNG [overlays].
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required ClipEdit edit,
    List<VideoOverlaySpec> overlays = const [],
    required ProcessingCancellation cancellation,
  });

  /// Probes display dimensions (accounting for rotation) and duration of [path].
  Future<VideoProbeResult> probe(String path);

  /// Extracts a scaled JPEG poster frame at [at] to [outputPath].
  /// Returns `true` if a non-empty JPEG was written.
  Future<bool> extractPoster({
    required String inputPath,
    required String outputPath,
    required Duration at,
    int maxWidth = 480,
  });

  /// Extracts a mono 16 kHz Ogg Opus audio segment for [window] to [outputPath].
  Future<void> extractCaptionAudio({
    required String inputPath,
    required String outputPath,
    required VideoAudioWindow window,
    required ProcessingCancellation cancellation,
  });
}
