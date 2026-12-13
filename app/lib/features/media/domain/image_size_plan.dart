import 'dart:math' as math;

import 'image_processor.dart';

/// The size rules of [processImageSync] as pure integer math, so a processor
/// that draws with the browser (the web worker) produces exactly the sizes it
/// declares and the server verifies (B14: declared width x height equal the
/// encoded JPEG's SOF). Every function here mirrors a step of the
/// `package:image` path; keep them in step.

/// A source rectangle (in oriented source pixels).
typedef CropRect = ({int x, int y, int width, int height});

/// One encode attempt: draw the crop into [width] x [height], JPEG [quality].
typedef EncodeAttempt = ({int width, int height, int quality});

/// How sharp a post photo is encoded. [high] is the default (2048 px at
/// quality 88); [standard] is a lighter size (1800 px at 80) that Settings >
/// Data usage picks when high-quality uploads are not allowed on the current
/// connection. Avatars ignore it.
enum ImageQuality { high, standard }

/// Standard post photo: full 1800 px at q80 (the thumbnail is as for [high]).
/// Deliberately above 1600: the feed reads a full size of 1600 px or less as a
/// legacy upload with a 400 px thumbnail (`PostMedia.thumbEdgeFor`) and would
/// load the full file, so a standard upload must stay recognisable as one
/// with a 1080 px thumbnail.
const kPostStandardFullEdge = 1800;
const kPostStandardFullQuality = 80;

/// Per-purpose output rules.
class PurposeSpec {
  const PurposeSpec._({
    required this.fullEdge,
    required this.thumbEdge,
    required this.maxFullBytes,
    required this.maxThumbBytes,
    required this.fullQuality,
    required this.thumbQuality,
  });

  final int fullEdge;
  final int thumbEdge;
  final int maxFullBytes;
  final int maxThumbBytes;

  /// The first JPEG quality tried; the ladder steps down from here.
  final int fullQuality;
  final int thumbQuality;

  static PurposeSpec of(
    ImagePurpose purpose, {
    ImageQuality quality = ImageQuality.high,
  }) => switch (purpose) {
    ImagePurpose.post when quality == ImageQuality.standard =>
      const PurposeSpec._(
        fullEdge: kPostStandardFullEdge,
        thumbEdge: kPostThumbEdge,
        maxFullBytes: kMaxFullBytes,
        maxThumbBytes: kMaxThumbBytes,
        fullQuality: kPostStandardFullQuality,
        thumbQuality: kPostThumbQuality,
      ),
    ImagePurpose.post => const PurposeSpec._(
      fullEdge: kPostFullEdge,
      thumbEdge: kPostThumbEdge,
      maxFullBytes: kMaxFullBytes,
      maxThumbBytes: kMaxThumbBytes,
      fullQuality: kPostFullQuality,
      thumbQuality: kPostThumbQuality,
    ),
    ImagePurpose.avatar => const PurposeSpec._(
      fullEdge: kAvatarFullEdge,
      thumbEdge: kAvatarThumbEdge,
      maxFullBytes: kMaxFullBytes,
      maxThumbBytes: kMaxThumbBytes,
      fullQuality: 80,
      thumbQuality: 70,
    ),
    ImagePurpose.chat => const PurposeSpec._(
      fullEdge: kChatFullEdge,
      thumbEdge: kChatThumbEdge,
      maxFullBytes: kMaxChatImageBytes,
      maxThumbBytes: kMaxThumbBytes,
      fullQuality: 82,
      thumbQuality: 70,
    ),
  };
}

/// The part of a [width] x [height] source a purpose keeps: the whole photo
/// for a post, the centered square for an avatar.
CropRect cropFor(ImagePurpose purpose, int width, int height) {
  switch (purpose) {
    case ImagePurpose.post:
    case ImagePurpose.chat:
      return (x: 0, y: 0, width: width, height: height);
    case ImagePurpose.avatar:
      final side = math.min(width, height);
      return (
        x: (width - side) ~/ 2,
        y: (height - side) ~/ 2,
        width: side,
        height: side,
      );
  }
}

/// [width] x [height] fitted into [edge] on its longest side; never upscaled.
/// Rounds like `copyResize` with one side given.
({int width, int height}) fitWithin(int width, int height, int edge) {
  if (math.max(width, height) <= edge) return (width: width, height: height);
  if (width >= height) {
    return (
      width: edge,
      height: math.max(1, (edge * (height / width)).round()),
    );
  }
  return (width: math.max(1, (edge * (width / height)).round()), height: edge);
}

/// The next, 75 % smaller size of the shrink ladder.
({int width, int height}) shrinkOnce(int width, int height) {
  final w = math.max(1, (width * 0.75).round());
  return (width: w, height: math.max(1, (w * (height / width)).round()));
}

/// Every attempt `_encodeWithin` makes, in order: fit into [edge], then
/// quality [quality] down to 40 in steps of 10 (88, 78, 68, 58, 48 for a post), then shrink by 75 % (six
/// sizes in total). The first attempt whose JPEG fits the cap wins.
Iterable<EncodeAttempt> encodeAttempts(
  int width,
  int height,
  int edge, {
  required int quality,
}) sync* {
  var size = fitWithin(width, height, edge);
  for (var shrink = 0; shrink < 6; shrink++) {
    for (var q = quality; q >= 40; q -= 10) {
      yield (width: size.width, height: size.height, quality: q);
    }
    size = shrinkOnce(size.width, size.height);
  }
}

/// The BlurHash source size of a [width] x [height] thumbnail: longest side
/// 32, the other at least 1 px.
({int width, int height}) blurhashSize(int width, int height) {
  final longest = math.max(width, height);
  return (
    width: math.max(1, (width * 32 / longest).round()),
    height: math.max(1, (height * 32 / longest).round()),
  );
}
