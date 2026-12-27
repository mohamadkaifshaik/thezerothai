import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/deferred_fonts.dart';
import '../../domain/image_preflight.dart';
import '../../domain/video_edit.dart';
import '../image/text_layer_paint.dart';

Future<List<VideoLayer>> renderVideoLayers(
  VideoProject project,
  int width,
  int height,
) async {
  final layers = <VideoLayer>[];
  final overlay = project.overlay;
  if (overlay != null) {
    // Drawn on a transparent PNG the size of the frame and centred on it,
    // so the text lands where the editor showed it on every transcoder.
    final frame = Size(width.toDouble(), height.toDouble());
    layers.add((
      png: await _png(
        frame,
        (canvas) => paintTextLayer(canvas, frame, overlay),
      ),
      position: VideoTextPosition.center,
      start: null,
      end: null,
    ));
  }
  for (final cue in project.captions) {
    final range = project.range;
    final start = cue.start < range.start ? range.start : cue.start;
    final end = cue.end > range.end ? range.end : cue.end;
    if (end <= start) continue;
    layers.add((
      png: await _textImage(cue.text, width, height),
      position: VideoTextPosition.bottom,
      start: start - range.start,
      end: end - range.start,
    ));
  }
  return layers;
}

/// The captions' text on a frame whose shorter side is [shortest].
TextStyle videoTextStyle(double shortest) => TextStyle(
  color: AppPhotoEditor.white,
  fontSize: shortest * .056,
  fontWeight: AppTypeTokens.weightUi,
);

/// The box behind each caption.
const videoCaptionBackground = AppPhotoEditor.captionBox;

Future<Uint8List> _textImage(String text, int width, int height) async {
  final shortest = math.min(width, height).toDouble();
  final padding = math.max(1.0, shortest * .018);
  final direction = RegExp(r'[\u0590-\u08ff]').hasMatch(text)
      ? ui.TextDirection.rtl
      : ui.TextDirection.ltr;
  final painter = TextPainter(
    text: TextSpan(text: text, style: videoTextStyle(shortest)),
    textAlign: TextAlign.center,
    textDirection: direction,
    maxLines: 4,
    ellipsis: '…',
  )..layout(maxWidth: math.max(1, width * .88 - padding * 2));
  try {
    final size = Size(
      painter.width + padding * 2,
      painter.height + padding * 2,
    );
    return await _png(size, (canvas) {
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(padding),
        ),
        Paint()..color = videoCaptionBackground,
      );
      painter.paint(canvas, Offset(padding, padding));
    });
  } finally {
    painter.dispose();
  }
}

Future<Uint8List> renderVideoCover(
  Uint8List bytes,
  int width,
  int height,
) async {
  preflightImage(bytes);
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 960,
    allowUpscaling: false,
  );
  final frame = await codec.getNextFrame().whenComplete(codec.dispose);
  final image = frame.image;
  try {
    final factor = math.min(1.0, 480 / math.max(width, height));
    final size = Size(
      math.max(1, (width * factor).floor()).toDouble(),
      math.max(1, (height * factor).floor()).toDouble(),
    );
    final original = Size(image.width.toDouble(), image.height.toDouble());
    final crop = applyBoxFit(BoxFit.cover, original, size).source;
    return await _png(size, (canvas) {
      canvas.drawColor(AppColors.onPhotoBackground, BlendMode.src);
      canvas.drawImageRect(
        image,
        Alignment.center.inscribe(crop, Offset.zero & original),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
  } finally {
    image.dispose();
  }
}

Future<Uint8List> _png(Size size, void Function(Canvas) draw) async {
  // Text overlays drawn into the video need the editor faces, not fallbacks.
  await deferredFontsReady();
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(size.width.ceil(), size.height.ceil());
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw const FormatException('Could not render the video artwork.');
      }
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
