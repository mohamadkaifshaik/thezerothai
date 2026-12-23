import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/svg_path_parser.dart';

part 'app_scene_data.dart';

/// The app's built-in drawings. They stand where there is no photo of
/// someone's own: a plan by its activity, a community by its category.
/// Nothing is uploaded or downloaded for them.
enum AppSceneKind { lake, court, coffee, books, hills, street, food, bike }

/// One shape of a drawing, on a 400 x 300 grid.
@immutable
class SceneShape {
  const SceneShape(
    this.path, {
    this.fill,
    this.stroke,
    this.width = 1,
    this.round = false,
    this.turn,
  });

  /// SVG path data.
  final String path;
  final int? fill;
  final int? stroke;
  final double width;

  /// Round line ends.
  final bool round;

  /// Turned by degrees about a point; [moved] shapes are drawn around that
  /// point instead of on the grid.
  final ({double degrees, double x, double y, bool moved})? turn;
}

/// The shapes of [kind], back to front.
List<SceneShape> sceneShapes(AppSceneKind kind) => _scenes[kind]!;

const Size _grid = Size(400, 300);

/// Where the whole grid is drawn so that it covers [size], centred.
Rect sceneCover(Size size) {
  final scale = math.max(size.width / _grid.width, size.height / _grid.height);
  return Rect.fromCenter(
    center: size.center(Offset.zero),
    width: _grid.width * scale,
    height: _grid.height * scale,
  );
}

/// [kind] drawn over the whole of its box, cut at the edges like a photo.
/// Decoration, hidden from a screen reader, unless [semanticLabel] says what
/// it shows.
class AppScene extends StatelessWidget {
  const AppScene(this.kind, {super.key, this.semanticLabel});

  final AppSceneKind kind;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final drawing = SizedBox.expand(
      child: CustomPaint(painter: _ScenePainter(kind)),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: drawing)
        : Semantics(image: true, label: label, child: drawing);
  }
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.kind);

  final AppSceneKind kind;

  /// Each drawing is recorded once and replayed at any size, so a list of
  /// plans parses no paths while it scrolls.
  static final Map<AppSceneKind, ui.Picture> _recorded = {};

  @override
  void paint(Canvas canvas, Size size) {
    final cover = sceneCover(size);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(cover.left, cover.top)
      ..scale(cover.width / _grid.width)
      ..drawPicture(_recorded[kind] ??= _record(kind))
      ..restore();
  }

  static ui.Picture _record(AppSceneKind kind) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final shape in sceneShapes(kind)) {
      final path = parseSvgPath(shape.path);
      final turn = shape.turn;
      if (turn != null) {
        canvas
          ..save()
          ..translate(turn.x, turn.y)
          ..rotate(turn.degrees * math.pi / 180);
        if (!turn.moved) canvas.translate(-turn.x, -turn.y);
      }
      if (shape.fill case final fill?) {
        canvas.drawPath(path, Paint()..color = Color(fill));
      }
      if (shape.stroke case final stroke?) {
        canvas.drawPath(
          path,
          Paint()
            ..color = Color(stroke)
            ..style = PaintingStyle.stroke
            ..strokeWidth = shape.width
            ..strokeCap = shape.round ? StrokeCap.round : StrokeCap.butt
            ..strokeJoin = shape.round ? StrokeJoin.round : StrokeJoin.miter,
        );
      }
      if (turn != null) canvas.restore();
    }
    return recorder.endRecording();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.kind != kind;
}
