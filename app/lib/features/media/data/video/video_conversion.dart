import 'dart:convert';
import 'dart:typed_data';

import '../../domain/video_edit.dart';

/// The largest posted clip, after encoding: the server takes only the encoded
/// output, so this is what is refused (see [clipTooLargeMessage]).
const maxClipBytes = 96 * 1024 * 1024;

/// The largest source the web build transcodes. Its ffmpeg.wasm worker holds
/// the source and the encoded clip in memory, so the web keeps a bound. Native
/// transcodes the file from disk and takes any source length. 96 MiB matches
/// the posted clip's budget.
const maxWebSourceBytes = maxClipBytes;

const clipTooLargeMessage =
    'This clip is still over 96 MiB after encoding. Trim it or choose a shorter one.';

/// The posted clip's video bitrate: 3.5 Mbit/s (sharp 1080p30, about what
/// Instagram serves) when that fits, otherwise the most that keeps the whole
/// clip, its 128 kbit/s audio and the container under [maxClipBytes] (92% of
/// it), and never below the earlier fixed 2.1 Mbit/s. A clip of unknown
/// [length] plans for the 5-minute limit (and the one extra second kept).
int videoBitrateFor(Duration? length) {
  const ceiling = 3500000;
  const floor = 2100000;
  const audio = 128000;
  final seconds =
      (length ?? const Duration(minutes: 5)).inMilliseconds / 1000 + 1;
  final fits = (maxClipBytes * 0.92 * 8 / seconds - audio).floor();
  return fits.clamp(floor, ceiling);
}

/// The encoder's peak rate for [bitrate]: 12% above it.
int _peakFor(int bitrate) => (bitrate * 1.12).round();
const unreadableClip = 'Could not decode this video. Choose another clip.';

class ClipEdit {
  const ClipEdit({
    this.start = Duration.zero,
    this.length,
    this.muted = false,
    this.maxEdge = 1920,
    this.videoBitrate,
  });

  final Duration start;
  final Duration? length;
  final bool muted;

  /// The longest side of the encoded clip.
  final int maxEdge;

  /// Instead of [videoBitrateFor] of a post.
  final int? videoBitrate;

  int get bitrate => videoBitrate ?? videoBitrateFor(length);
}

String _videoScale(int edge) =>
    "scale='min($edge,iw)':'min($edge,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1";

typedef ConvertedClip = ({
  Uint8List video,
  Uint8List poster,
  String metadata,
  String fullMd5,
});

// Only self-contained media containers. In particular, never open playlists,
// network URLs, or external tracks referenced by an input.
List<String> encodeClip(
  String input,
  String output, {
  required bool web,
  ClipEdit edit = const ClipEdit(),
  List<({String path, VideoLayer layer})> artwork = const [],
}) => _encodeArgs(input, output, web, edit, artwork, edit.bitrate);

List<String> _encodeArgs(
  String input,
  String output,
  bool web,
  ClipEdit edit,
  List<({String path, VideoLayer layer})> artwork,
  int bitrate,
) => [
  '-v', 'error', '-protocol_whitelist', 'file', '-format_whitelist',
  'mov,matroska,webm,avi,asf,flv,mpeg,mpegts,ogg,3gp,m4v,h264,hevc',
  if (edit.start > Duration.zero) ...['-ss', _seconds(edit.start)],
  '-i', input,
  for (final item in artwork) ...[
    '-f',
    'image2',
    '-pattern_type',
    'none',
    '-i',
    item.path,
  ],
  if (artwork.isEmpty) ...[
    '-map',
    '0:V:0',
    '-vf',
    _videoScale(edit.maxEdge),
  ] else ...[
    '-filter_complex_threads',
    '1',
    '-filter_complex',
    _videoGraph(artwork, edit.maxEdge),
    '-map',
    '[edited]',
  ],
  if (edit.muted) '-an' else ...['-map', '0:a:0?'],
  '-map_metadata', '-1',
  '-map_chapters', '-1',
  if (web) ...[
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-crf',
    '23',
  ] else ...[
    '-c:v',
    'libopenh264',
    '-b:v',
    '${bitrate ~/ 1000}k',
  ],
  '-pix_fmt', 'yuv420p',
  '-threads', '2',
  '-maxrate', '${_peakFor(bitrate) ~/ 1000}k',
  '-bufsize', '${2 * _peakFor(bitrate) ~/ 1000}k',
  // Frequent keyframes keep server-side frame sampling and feed seeking cheap.
  '-force_key_frames',
  'expr:gte(t,n_forced*2)',
  '-fpsmax',
  '30',
  '-c:a',
  'aac',
  '-ac',
  '2',
  '-b:a',
  '128k',
  // Keep one extra second so an overlong recording is refused, never posted truncated.
  '-t', edit.length == null ? '301' : _seconds(edit.length!),
  '-movflags', '+faststart', output,
];

String _videoGraph(
  List<({String path, VideoLayer layer})> artwork,
  int maxEdge,
) {
  final graph = <String>['[0:V:0]${_videoScale(maxEdge)}[v0]'];
  for (final (index, item) in artwork.indexed) {
    final layer = item.layer;
    final y = switch (layer.position) {
      VideoTextPosition.top => 'H*0.07',
      VideoTextPosition.center => '(H-h)/2',
      VideoTextPosition.bottom => 'H-h-H*0.07',
    };
    final start = layer.start;
    final end = layer.end;
    final when = start == null || end == null
        ? ''
        : ":enable='gte(t,${_seconds(start)})*lt(t,${_seconds(end)})'";
    final next = index == artwork.length - 1 ? 'edited' : 'v${index + 1}';
    graph.add('[v$index][${index + 1}:v:0]overlay=x=(W-w)/2:y=$y$when[$next]');
  }
  return graph.join(';');
}

String _seconds(Duration duration) =>
    (duration.inMicroseconds / Duration.microsecondsPerSecond).toStringAsFixed(
      6,
    );

List<String> encodeCaptionAudio(
  String input,
  String output,
  VideoAudioWindow window,
) => [
  '-v',
  'error',
  '-protocol_whitelist',
  'file',
  '-f',
  'mov',
  '-ss',
  _seconds(window.start),
  '-i',
  input,
  '-map',
  '0:a:0',
  '-vn',
  '-sn',
  '-dn',
  '-map_metadata',
  '-1',
  '-t',
  _seconds(window.length),
  '-ac',
  '1',
  '-ar',
  '16000',
  '-c:a',
  'libopus',
  '-b:a',
  '20k',
  '-vbr',
  'off',
  '-f',
  'ogg',
  output,
];

List<String> probeClip(String output, String metadata) => [
  '-v',
  'error',
  '-select_streams',
  'v:0',
  '-show_entries',
  'stream=width,height:format=duration',
  '-of',
  'json',
  '-o',
  metadata,
  output,
];

List<String> extractPoster(String output, String poster, {Duration? at}) => [
  '-v',
  'error',
  if (at != null && at > Duration.zero) ...['-ss', _seconds(at)],
  '-i',
  output,
  '-frames:v',
  '1',
  '-vf',
  "scale='min(iw,480)':-1",
  '-q:v',
  '3',
  poster,
];

/// A seek past the last decoded frame can succeed without writing a JPEG.
/// Retry a little earlier for low frame-rate clips, then fall back to frame 0.
Iterable<List<String>> posterCandidates(
  String input,
  String output,
  Duration? at,
) sync* {
  if (at != null && at > Duration.zero) {
    yield extractPoster(input, output, at: at);
    const lookBack = Duration(seconds: 1);
    if (at > lookBack) yield extractPoster(input, output, at: at - lookBack);
  }
  yield extractPoster(input, output);
}

/// How long the encoded clip is ([clipDimensions] checks it).
Duration clipDuration(String metadata) => Duration(
  milliseconds:
      (double.parse(
                (jsonDecode(metadata) as Map)['format']['duration'] as String,
              ) *
              1000)
          .round(),
);

({int width, int height}) clipDimensions(String metadata) {
  final info = jsonDecode(metadata) as Map<String, dynamic>;
  final duration = double.tryParse(info['format']['duration'] as String? ?? '');
  if (duration == null || !duration.isFinite || duration <= 0) {
    throw const FormatException(unreadableClip);
  }
  if (duration > 300) {
    throw const FormatException('Choose a clip up to 5 minutes.');
  }
  final stream = (info['streams'] as List).single as Map;
  return (width: stream['width'] as int, height: stream['height'] as int);
}
