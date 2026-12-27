import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerScrollEvent, PointerSignalEvent;
import 'package:material_ui/material_ui.dart';

import '../../../domain/edit_layer.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// The main screen's canvas, whose texts and added photos are items: a tap
/// on a text edits it ([onEditText] with its index in the layers); one
/// finger drags an item, two pinch and turn it, and the mouse wheel over it
/// resizes it. While an item moves, the trash shows; let go over it to
/// remove the item.
///
/// The moving item is drawn over the canvas (the original hidden) and goes
/// into the session once, when the last finger lifts.
class CanvasItems extends StatefulWidget {
  const CanvasItems({
    super.key,
    required this.session,
    required this.enabled,
    required this.onEditText,
  });

  final EditorSession session;

  /// Off while the photo loads or Next is flattening.
  final bool enabled;
  final ValueChanged<int> onEditText;

  /// How far above the canvas's bottom the trash sits.
  static const double trashLift = 72;

  /// How close (to its centre) the finger must come for the trash to take
  /// the item.
  static const double trashReach = 48;

  @override
  State<CanvasItems> createState() => _CanvasItemsState();
}

/// An item being moved: [layer] is [base] after the fingers' moves since
/// [anchor].
class _Move {
  _Move(this.original) : base = original, layer = original;

  /// The instance in the session's layers.
  final EditLayer original;
  EditLayer base;
  EditLayer layer;
  Offset anchor = Offset.zero;
  bool overTrash = false;

  /// The mouse wheel resizes it: it stays where it is, so there is no trash.
  bool wheel = false;
}

class _CanvasItemsState extends State<CanvasItems> {
  EditorViewport? _viewport;
  Size _area = Size.zero;

  /// The fingers down on the canvas.
  final Set<int> _pointers = {};

  /// The item under the first finger, until the fingers start moving.
  EditLayer? _pressed;
  _Move? _move;

  EditorSession get _session => widget.session;

  Offset get _trash =>
      Offset(_area.width / 2, _area.height - CanvasItems.trashLift - 32);

  /// The part of the photo the canvas shows (the crop), in local pixels.
  Rect _visible(EditorViewport viewport) => viewport.visibleRect(_session.edit);

  /// The topmost item drawn at [local], if any. Outside the crop nothing
  /// is drawn, so nothing is hit.
  EditLayer? _itemAt(Offset local) {
    final photo = _session.photo;
    final viewport = _viewport;
    if (photo == null || viewport == null) return null;
    if (!_visible(viewport).contains(local)) return null;
    final painter = LayerPainter(
      photo: photo,
      edit: _session.edit,
      images: _session.images,
    );
    final at = viewport.toPhoto(local);
    final own = painter.size;
    return painter.itemAt(Offset(at.dx * own.width, at.dy * own.height));
  }

  void _down(PointerDownEvent event) {
    // A press takes over from the wheel.
    if (_move?.wheel ?? false) {
      _wheelRest?.cancel();
      _finish();
    }
    _pointers.add(event.pointer);
    if (_move == null && _pressed == null) {
      _pressed = _itemAt(event.localPosition);
    }
  }

  void _up(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.isNotEmpty) return;
    _pressed = null;
    _finish();
  }

  /// The end of the wheel's turning: the size goes into the session then, not
  /// at every notch.
  Timer? _wheelRest;

  @override
  void dispose() {
    _wheelRest?.cancel();
    super.dispose();
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    if (_pointers.isNotEmpty) return;
    var move = _move;
    if (move == null) {
      final item = _itemAt(event.localPosition);
      if (item == null) return;
      move = _Move(item)..wheel = true;
    }
    final factor = event.scrollDelta.dy < 0 ? 1.05 : 1 / 1.05;
    final next = switch (move.layer) {
      final TextLayer t => t.copyWith(scale: t.scale * factor),
      final PhotoLayer p => p.copyWith(size: p.size * factor),
      final other => other,
    };
    setState(() => _move = move!..layer = next);
    _wheelRest?.cancel();
    _wheelRest = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _finish();
    });
  }

  void _tap(TapUpDetails details) {
    final item = _itemAt(details.localPosition);
    if (item is! TextLayer) return;
    final i = _session.edit.layers.indexWhere((l) => identical(l, item));
    if (i >= 0) widget.onEditText(i);
  }

  /// Also called when a finger comes or goes mid-move: the move carries on
  /// from where the item is.
  void _start(ScaleStartDetails details) {
    final move = _move ?? (_pressed == null ? null : _Move(_pressed!));
    if (move == null) return;
    move
      ..base = move.layer
      ..anchor = details.localFocalPoint;
    setState(() => _move = move);
  }

  void _update(ScaleUpdateDetails details) {
    final move = _move;
    final photo = _viewport?.photoRect;
    if (move == null || photo == null) return;
    final shift = details.localFocalPoint - move.anchor;
    final dx = shift.dx / photo.width;
    final dy = shift.dy / photo.height;
    final scale = details.scale;
    final turn = details.rotation;
    setState(() {
      move.layer = switch (move.base) {
        final TextLayer t => t.copyWith(
          x: t.x + dx,
          y: t.y + dy,
          scale: t.scale * scale,
          angle: t.angle + turn,
        ),
        final PhotoLayer p => p.copyWith(
          x: p.x + dx,
          y: p.y + dy,
          size: p.size * scale,
          angle: p.angle + turn,
        ),
        final other => other,
      };
      move.overTrash =
          (details.localFocalPoint - _trash).distance <= CanvasItems.trashReach;
    });
  }

  /// Puts the moved item into the session, or removes it over the trash.
  void _finish() {
    final move = _move;
    if (move == null) return;
    setState(() => _move = null);
    final edit = _session.edit;
    final layers = [...edit.layers];
    final i = layers.indexWhere((l) => identical(l, move.original));
    if (i < 0) return;
    if (move.overTrash) {
      layers.removeAt(i);
    } else if (move.layer != move.original) {
      // Handled by the user, the item may now be on another collage cell's
      // picture: it forgets its cell and is placed again by where it lies
      // (see pinLayersToCollage). A pinch or turn moves its centre too (the
      // fingers' focal point drifts), so any change counts, not just a drag.
      layers[i] = move.layer.withCell(null);
    } else {
      return;
    }
    _session.apply(edit.withLook(layers: layers));
  }

  @override
  void didUpdateWidget(CanvasItems oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Disabled, the overlay goes and its fingers' ups with it: drop the move.
    if (!widget.enabled) {
      _pointers.clear();
      _pressed = null;
      _move = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return EditorCanvas(
      session: _session,
      hidden: _move?.original,
      overlay: (context, viewport) => LayoutBuilder(
        builder: (context, constraints) {
          _viewport = viewport;
          _area = constraints.biggest;
          return _overlay(viewport);
        },
      ),
    );
  }

  /// A `Photo overlay` node over each added photo's visible part, for
  /// screen readers (the photos are painted, not widgets).
  List<Widget> _photoLabels(EditorViewport viewport) {
    final photo = _session.photo;
    if (photo == null) return const [];
    final painter = LayerPainter(
      photo: photo,
      edit: _session.edit,
      images: _session.images,
    );
    final scale = viewport.photoRect.width / painter.size.width;
    final visible = _visible(viewport);
    return [
      for (final layer in _session.edit.layers.whereType<PhotoLayer>())
        if (!identical(layer, _move?.original))
          if (painter.itemSize(layer) case final size?)
            if (_turnedBounds(
                  viewport.toLocal((x: layer.x, y: layer.y)),
                  size * scale,
                  layer.angle,
                ).intersect(visible)
                case final rect when rect.width > 0 && rect.height > 0)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: Semantics(
                    image: true,
                    label: 'Photo overlay',
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
    ];
  }

  /// The upright box round a [size] rect centred on [centre], turned by
  /// [angle].
  static Rect _turnedBounds(Offset centre, Size size, double angle) {
    final c = math.cos(angle).abs();
    final s = math.sin(angle).abs();
    return Rect.fromCenter(
      center: centre,
      width: size.width * c + size.height * s,
      height: size.width * s + size.height * c,
    );
  }

  Widget _overlay(EditorViewport viewport) {
    if (!widget.enabled) return const SizedBox.expand();
    final labels = _photoLabels(viewport);
    // Keyed, so the gesture in progress survives the move's widgets coming
    // and going around it.
    final input = Positioned.fill(
      key: const ValueKey('input'),
      child: Listener(
        onPointerDown: _down,
        onPointerSignal: _wheel,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: GestureDetector(
          // A tap picks what is under the finger, which a screen reader
          // cannot aim at; the items have labels of their own.
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          // The pinch's scale counts from where the fingers landed.
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: _tap,
          onScaleStart: _start,
          onScaleUpdate: _update,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final move = _move;
    final photo = _session.photo;
    if (move == null || photo == null) {
      return Stack(children: [...labels, input]);
    }
    final pr = viewport.photoRect;
    final edit = _session.edit;
    final visible = _visible(viewport);
    final painter = LayerPainter(
      photo: photo,
      edit: edit.withLook(layers: [move.layer]),
      images: _session.images,
      paintPhoto: false,
    );
    final own = painter.size;
    final box = painter.itemSize(move.layer);
    final (x, y, angle) = switch (move.layer) {
      TextLayer(:final x, :final y, :final angle) => (x, y, angle),
      PhotoLayer(:final x, :final y, :final angle) => (x, y, angle),
      _ => (0.0, 0.0, 0.0),
    };
    return Stack(
      children: [
        ...labels,
        // The item where the fingers have it, clipped to the visible photo.
        Positioned.fromRect(
          rect: visible,
          child: IgnorePointer(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: 0,
                minHeight: 0,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Transform.translate(
                  offset: pr.topLeft - visible.topLeft,
                  child: Opacity(
                    opacity: move.overTrash ? 0.4 : 1,
                    child: CustomPaint(size: pr.size, painter: painter),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (box != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _DashedOutline(
                  centre: viewport.toLocal((x: x, y: y)),
                  size: box * (pr.width / own.width),
                  angle: angle,
                ),
              ),
            ),
          ),
        input,
        if (!move.wheel)
          Positioned(
            left: 0,
            right: 0,
            bottom: CanvasItems.trashLift,
            child: IgnorePointer(
              child: Center(
                child: SizedBox.square(
                  dimension: 64,
                  child: Center(child: TrashTarget(active: move.overTrash)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The dashed frame round a moving item.
class _DashedOutline extends CustomPainter {
  const _DashedOutline({
    required this.centre,
    required this.size,
    required this.angle,
  });

  final Offset centre;
  final Size size;
  final double angle;

  static const double _dash = 6;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size _) {
    final frame = Path()
      ..addRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: size.width,
          height: size.height,
        ),
      );
    final dashes = Path();
    for (final ui.PathMetric metric in frame.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        dashes.addPath(metric.extractPath(d, d + _dash), Offset.zero);
      }
    }
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(angle);
    canvas.drawPath(
      dashes,
      Paint()
        ..color = EditorColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DashedOutline old) =>
      old.centre != centre || old.size != size || old.angle != angle;
}
