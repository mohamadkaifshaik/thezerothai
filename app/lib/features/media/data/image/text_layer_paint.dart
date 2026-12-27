import 'package:flutter/painting.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/edit_layer.dart';

// How a [TextLayer] is drawn, shared by the photo editor (its canvas and the
// flattened markup) and the video editor (its preview and the full-frame
// overlay PNG), so what the editors show is what gets posted.

const _white = AppPhotoEditor.white;
const _black = AppPhotoEditor.black;

/// The text and pill colours of [t] in its [TextLook].
({Color text, Color? background}) resolveTextLook(TextLayer t) {
  final color = Color(t.color);
  final isWhite = t.color == 0xffffffff;
  return switch (t.look) {
    TextLook.filled => (text: _white, background: isWhite ? _black : color),
    TextLook.plain => (text: color, background: null),
    TextLook.inverse =>
      isWhite
          ? (text: _black, background: _white)
          : (text: color, background: _white),
  };
}

/// The style of [t] on a picture whose shorter side is [shortSide].
TextStyle textStyleFor(TextLayer t, double shortSide) {
  final (family, weight, fallback) = switch (t.font) {
    TextFont.basic => ('Inter', AppTypeTokens.weightLabel, null),
    TextFont.strong => ('Inter', AppTypeTokens.weightDisplay, null),
    // Bundled (Courier Prime, Abril Fatface): CanvasKit on the web resolves
    // no generic or system families.
    TextFont.typewriter => (
      'EditorTypewriter',
      null,
      const ['monospace', 'Courier', 'Menlo'],
    ),
    // Abril Fatface has a single weight; a heavier one would be faked.
    TextFont.poster => (
      'EditorPoster',
      AppTypeTokens.weightBody,
      const ['serif', 'Georgia', 'Times New Roman'],
    ),
  };
  return TextStyle(
    color: resolveTextLook(t).text,
    fontSize: t.size * shortSide * t.scale,
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontWeight: weight,
    fontStyle: t.font == TextFont.strong ? FontStyle.italic : null,
  );
}

/// [t]'s text laid out as [paintTextLayer] draws it on a picture of [size]:
/// centred, wrapped at 0.9 of the width, as wide as its longest line. The
/// caller disposes it.
TextPainter layoutTextLayer(TextLayer t, Size size) => TextPainter(
  text: TextSpan(text: t.text, style: textStyleFor(t, size.shortestSide)),
  textDirection: TextDirection.ltr,
  textAlign: TextAlign.center,
  textWidthBasis: TextWidthBasis.longestLine,
)..layout(maxWidth: 0.9 * size.width);

/// The pill around laid-out text [text] of [fontSize]: also a text's bounds
/// when it has no pill.
Size textPillSize(Size text, double fontSize) =>
    Size(text.width + 0.6 * fontSize, text.height + 0.3 * fontSize);

/// Draws [t] on a picture of [size] (canvas origin at its top left): the
/// pill, if its look has one, then the text, centred on `(x, y)` and turned
/// by its angle.
void paintTextLayer(Canvas canvas, Size size, TextLayer t) {
  final fontSize = textStyleFor(t, size.shortestSide).fontSize!;
  final painter = layoutTextLayer(t, size);
  try {
    canvas.save();
    canvas.translate(t.x * size.width, t.y * size.height);
    canvas.rotate(t.angle);
    final background = resolveTextLook(t).background;
    if (background != null) {
      final pill = textPillSize(painter.size, fontSize);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: pill.width,
            height: pill.height,
          ),
          Radius.circular(0.25 * fontSize),
        ),
        Paint()..color = background,
      );
    }
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
  } finally {
    painter.dispose();
  }
}
