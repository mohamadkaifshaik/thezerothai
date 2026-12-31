import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'edit_layer.dart';
import 'photo_edit.dart';

typedef VideoEdit = ({Duration start, Duration end, bool muted});

enum VideoTextPosition { top, center, bottom }

const kAllowVideoDownload = 16;

enum VideoLabel {
  nudity(1, 'Nudity'),
  violence(2, 'Violence'),
  sensitive(4, 'Other sensitive content'),
  ai(8, 'Made with AI');

  const VideoLabel(this.bit, this.label);
  final int bit;
  final String label;

  static List<VideoLabel> warnings(int flags) => [
    for (final label in values)
      if (label != ai && flags & label.bit != 0) label,
  ];
}

/// The longest caption, as the server and an imported file allow.
const kMaxCaptionLength = 240;

typedef VideoCaption = ({Duration start, Duration end, String text});
typedef VideoAudioWindow = ({Duration start, Duration length});
typedef VideoLayer = ({
  Uint8List png,
  VideoTextPosition position,
  Duration? start,
  Duration? end,
});

/// Everything the video editor changes. Times refer to the clip the editor
/// opened (the picked file), before trimming.
@immutable
class VideoProject {
  const VideoProject({
    required this.range,
    this.overlay,
    this.captions = const [],
    this.coverFrame,
    this.coverImage,
    this.coverSource,
    this.coverEdit,
    this.labels = 0,
  });

  final VideoEdit range;

  /// The text drawn over the whole clip: `x`/`y` are fractions of the
  /// frame, `size` a fraction of its shorter side (as on a photo).
  final TextLayer? overlay;
  final List<VideoCaption> captions;

  /// Position in the source clip, before trimming.
  final Duration? coverFrame;

  /// The cover as posted: an uploaded image, or the cover picture with the
  /// photo editor's [coverEdit] applied.
  final Uint8List? coverImage;

  /// The picture [coverEdit] applies to (the chosen frame, or the uploaded
  /// image), so the cover's edits stay editable.
  final Uint8List? coverSource;
  final PhotoEdit? coverEdit;
  final int labels;

  /// Whether posting draws anything over the frames, which needs the
  /// output size.
  bool get hasLayers => overlay != null || captions.isNotEmpty;

  VideoProject copyWith({
    VideoEdit? range,
    TextLayer? Function()? overlay,
    List<VideoCaption>? captions,
    Duration? Function()? coverFrame,
    Uint8List? Function()? coverImage,
    Uint8List? Function()? coverSource,
    PhotoEdit? Function()? coverEdit,
    int? labels,
  }) => VideoProject(
    range: range ?? this.range,
    overlay: overlay == null ? this.overlay : overlay(),
    captions: captions ?? this.captions,
    coverFrame: coverFrame == null ? this.coverFrame : coverFrame(),
    coverImage: coverImage == null ? this.coverImage : coverImage(),
    coverSource: coverSource == null ? this.coverSource : coverSource(),
    coverEdit: coverEdit == null ? this.coverEdit : coverEdit(),
    labels: labels ?? this.labels,
  );

  /// Cover images compare by identity: the editor never rebuilds the same
  /// bytes into a new list.
  @override
  bool operator ==(Object other) =>
      other is VideoProject &&
      other.range == range &&
      other.overlay == overlay &&
      listEquals(other.captions, captions) &&
      other.coverFrame == coverFrame &&
      identical(other.coverImage, coverImage) &&
      identical(other.coverSource, coverSource) &&
      other.coverEdit == coverEdit &&
      other.labels == labels;

  @override
  int get hashCode => Object.hash(
    range,
    overlay,
    Object.hashAll(captions),
    coverFrame,
    identityHashCode(coverImage),
    identityHashCode(coverSource),
    coverEdit,
    labels,
  );
}

/// The size a clip of [width] × [height] (as displayed) is posted at: fitted
/// into [max] × [max], never enlarged, each side floored to an even number.
/// This is the Android and iOS transcoders' rule; ffmpeg on the web lands
/// within a pixel of it.
({int width, int height}) postedVideoFrame(
  int width,
  int height, {
  int max = 1920,
}) {
  if (width <= 0 || height <= 0) return (width: 0, height: 0);
  final scale = [
    1.0,
    max / width,
    max / height,
  ].reduce((a, b) => a < b ? a : b);
  int even(double side) => (side.floor() ~/ 2 * 2).clamp(2, 1 << 30);
  return (width: even(width * scale), height: even(height * scale));
}

List<VideoAudioWindow> captionWindows(VideoEdit range) {
  // Leave time for the encoder's last audio packet inside the RPC limit.
  const maximum = Duration(seconds: 54);
  return [
    for (var start = range.start; start < range.end; start += maximum)
      (
        start: start,
        length: range.end - start < maximum ? range.end - start : maximum,
      ),
  ];
}

/// The cues of a caption file, which must be UTF-8 ([parseVideoCaptions]).
List<VideoCaption> readVideoCaptions(List<int> bytes) {
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException(
      'Save the captions as UTF-8 text, then choose the file again.',
    );
  }
  return parseVideoCaptions(text);
}

/// Read plain-text cues from a WebVTT or SubRip file. Times refer to the
/// source clip so the cues stay aligned if the trim range changes.
List<VideoCaption> parseVideoCaptions(String input) {
  final lines = input.replaceFirst('\ufeff', '').replaceAll('\r', '').trim();
  final result = <VideoCaption>[];
  for (final block in lines.split(RegExp(r'\n[ \t]*\n'))) {
    final rows = block.split('\n');
    if (rows.first.startsWith('WEBVTT') ||
        rows.first.startsWith('NOTE ') ||
        rows.first == 'NOTE' ||
        rows.first == 'STYLE' ||
        rows.first == 'REGION') {
      continue;
    }
    final index = rows.indexWhere((line) => line.contains('-->'));
    if (index < 0 || index == rows.length - 1) {
      throw const FormatException('Use a valid SRT or WebVTT caption file.');
    }
    final times = rows[index].split('-->');
    if (times.length != 2) {
      throw const FormatException('A caption has an invalid timestamp.');
    }
    final start = _captionTime(times[0].trim());
    final end = _captionTime(times[1].trim().split(RegExp(r'\s+')).first);
    final text = rows
        .skip(index + 1)
        .join('\n')
        .replaceAll(RegExp(r'</?[A-Za-z][^>]*>'), '')
        .trim();
    if (end <= start || text.isEmpty || text.runes.length > kMaxCaptionLength) {
      throw const FormatException(
        'Each caption needs a valid range and 1–240 characters.',
      );
    }
    result.add((start: start, end: end, text: text));
  }
  if (result.isEmpty || result.length > 60) {
    throw const FormatException('Choose a caption file with 1–60 cues.');
  }
  result.sort((a, b) => a.start.compareTo(b.start));
  for (var i = 1; i < result.length; i++) {
    if (result[i].start < result[i - 1].end) {
      throw const FormatException('The caption ranges must not overlap.');
    }
  }
  return List.unmodifiable(result);
}

Duration _captionTime(String value) {
  final match = RegExp(r'^(?:(\d{1,3}):)?([0-5]\d):([0-5]\d)[.,](\d{3})$')
      .firstMatch(value);
  if (match == null) {
    throw const FormatException('A caption has an invalid timestamp.');
  }
  return Duration(
    hours: int.parse(match[1] ?? '0'),
    minutes: int.parse(match[2]!),
    seconds: int.parse(match[3]!),
    milliseconds: int.parse(match[4]!),
  );
}
