import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// How far past the fitted size the full-screen viewer keeps detail: a photo is
/// decoded sharp up to 2x zoom, and softens only beyond that (the viewer goes
/// to 4x).
const double kViewerZoomHeadroom = 2;

/// The width, in pixels, to decode a [width] x [height] photo at when the
/// viewer shows it with `BoxFit.contain` in [viewport] (logical pixels) at
/// [devicePixelRatio]: the fitted width on screen times [headroom], never more
/// than the photo itself. Decoding at the original size cost up to 64 MB per
/// photo for older 4096 px uploads (media audit M-11, F8).
///
/// When the size is unknown (0), caps at the viewport's longest physical side
/// times [headroom]; a decode never upscales, so a smaller photo is unchanged.
int viewerDecodeWidth({
  required Size viewport,
  required double devicePixelRatio,
  required int width,
  required int height,
  double headroom = kViewerZoomHeadroom,
}) {
  final longest = (viewport.longestSide * devicePixelRatio * headroom).ceil();
  if (width <= 0 || height <= 0 || viewport.isEmpty) {
    return math.max(1, longest);
  }
  final fit = math.min(viewport.width / width, viewport.height / height);
  final onScreen = width * fit * devicePixelRatio;
  return math.max(1, math.min(width, (onScreen * headroom).ceil()));
}
