import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';

/// Which brush [BrushMode] is: X's Draw or Blur.
enum BrushKind { draw, blur }

/// The Draw and Blur tools: the photo, drawn on with one finger or the mouse,
/// and the brush's settings.
///
/// Draw paints [StrokeLayer]s in the `Brush colour` (Red at first) or, with
/// `Eraser` on, erases earlier strokes; Blur paints [PixelateStroke]s.
/// `Undo` takes back the newest stroke of this brush in the whole edit
/// (Draw's newest [StrokeLayer], Blur's newest [PixelateStroke]), earlier
/// visits' included: strokes stay editable after Done, as in X. The changes
/// paint live, through the same painter as the flattened PNG, and join the
/// edit only on Done ([onDone]). Cancel and system back ([onCancel], called
/// by the host's `PopScope`) drop them, leaving the edit as it was on entry.
class BrushMode extends StatefulWidget {
  const BrushMode({
    super.key,
    required this.kind,
    required this.session,
    required this.onDone,
    required this.onCancel,
  });

  final BrushKind kind;
  final EditorSession session;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  @override
  State<BrushMode> createState() => _BrushModeState();
}

class _BrushModeState extends State<BrushMode> {
  /// The edit's layers as this visit leaves them: those on entry, less the
  /// undone strokes, plus the new ones.
  late final _layers = <EditLayer>[...widget.session.edit.layers];

  /// The stroke under the finger: its pointer, its points and the last
  /// point's local position (for the spacing).
  int? _pointer;
  final _points = <LayerPoint>[];
  Offset _last = Offset.zero;

  bool _eraser = false;
  int _color = _red;
  late double _width = _sizes.initial;

  static const _red = 0xffff3b30;

  /// Points closer than this to the last one (logical px) are skipped.
  static const double _spacing = 1.5;

  /// The photo's shorter side as it is on screen, for the dot that shows the
  /// brush's real size.
  final _shortSide = ValueNotifier<double>(0);

  @override
  void dispose() {
    _shortSide.dispose();
    super.dispose();
  }

  bool get _draw => widget.kind == BrushKind.draw;

  ({double min, double max, double initial}) get _sizes => _draw
      ? (min: 0.004, max: 0.05, initial: 0.015)
      : (min: 0.02, max: 0.12, initial: 0.06);

  /// [points] as a layer of this brush. The list is copied: layers are
  /// immutable and compare by value.
  EditLayer _layerOf(List<LayerPoint> points) {
    final fixed = List<LayerPoint>.unmodifiable(points);
    return _draw
        ? StrokeLayer(
            points: fixed,
            color: _color,
            width: _width,
            erase: _eraser,
          )
        : PixelateStroke(points: fixed, width: _width);
  }

  /// Whether [layer] is one this brush paints, and so can undo.
  bool _ownStroke(EditLayer layer) =>
      _draw ? layer is StrokeLayer : layer is PixelateStroke;

  /// The session's edit with this visit's changes, and the stroke being
  /// drawn.
  PhotoEdit _working() => widget.session.edit.withLook(
    layers: [..._layers, if (_pointer != null) _layerOf(_points)],
  );

  /// The visible (cropped) photo in the canvas's local pixels.
  Rect _visible(EditorViewport viewport) =>
      viewport.visibleRect(widget.session.edit);

  LayerPoint _at(EditorViewport viewport, Offset local) {
    final p = viewport.toPhoto(local);
    return (x: p.dx, y: p.dy);
  }

  void _down(PointerDownEvent event, EditorViewport viewport) {
    if (_pointer != null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    if (!_visible(viewport).contains(event.localPosition)) return;
    setState(() {
      _pointer = event.pointer;
      _points.add(_at(viewport, event.localPosition));
      _last = event.localPosition;
    });
  }

  void _move(PointerMoveEvent event, EditorViewport viewport) {
    if (event.pointer != _pointer) return;
    if ((event.localPosition - _last).distance < _spacing) return;
    setState(() {
      _points.add(_at(viewport, event.localPosition));
      _last = event.localPosition;
    });
  }

  void _up(PointerEvent event, {required bool keep}) {
    if (event.pointer != _pointer) return;
    setState(() {
      if (keep) _layers.add(_layerOf(_points));
      _pointer = null;
      _points.clear();
    });
  }

  void _undo() => setState(() {
    final i = _layers.lastIndexWhere(_ownStroke);
    if (i >= 0) _layers.removeAt(i);
  });

  void _done() =>
      widget.onDone(widget.session.edit.withLook(layers: [..._layers]));

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: _draw ? 'Draw' : 'Blur',
    onCancel: widget.onCancel,
    onDone: _done,
    stage: _canvas(),
    panel: _panel,
  );

  /// Draw's colours, the brush's size beside a dot of that size, then Undo
  /// and Eraser.
  Widget _panel(BuildContext context, bool wide) {
    final sizes = _sizes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_draw)
          EditorSection(
            wide: wide,
            label: 'Colour',
            labelSpoken: false,
            inset: false,
            child: EditorSwatches(
              label: 'Brush colour',
              wide: wide,
              selected: _color,
              onSelected: (argb) => setState(() {
                _color = argb;
                // Picking a colour is to draw with it.
                _eraser = false;
              }),
            ),
          ),
        EditorSection(
          wide: wide,
          label: 'Brush size',
          labelSpoken: false,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              SizedBox.square(
                dimension: _dotBox,
                child: Center(
                  child: ValueListenableBuilder<double>(
                    valueListenable: _shortSide,
                    builder: (context, side, _) {
                      final size = (_width * side).clamp(2.0, _dotBox);
                      return Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _draw && !_eraser ? Color(_color) : null,
                          border: _draw && !_eraser && _color != _black
                              ? null
                              : Border.all(
                                  color: EditorColors.onButton,
                                  width: _draw && !_eraser ? 1 : 2,
                                ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Expanded(
                child: EditorSizeSlider(
                  value: _width,
                  min: sizes.min,
                  max: sizes.max,
                  label: 'Brush size',
                  tapered: _draw,
                  onChanged: (v) => setState(() => _width = v),
                ),
              ),
            ],
          ),
        ),
        EditorSection(
          wide: wide,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: EditorPill(
                  label: 'Undo',
                  icon: DzIcons.undo,
                  onPressed: _layers.any(_ownStroke) ? _undo : null,
                ),
              ),
              if (_draw)
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      selected: _eraser,
                      child: EditorPill(
                        label: 'Eraser',
                        icon: DzIcons.eraser,
                        light: _eraser,
                        onPressed: () => setState(() => _eraser = !_eraser),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (!_draw)
          EditorHint('Draw over anything you want pixelated.', wide: wide),
      ],
    );
  }

  /// The box the size dot is drawn in, and the most it shows.
  static const double _dotBox = 44;
  static const _black = 0xff000000;

  /// The photo with the strokes, taking one finger anywhere on the visible
  /// photo.
  Widget _canvas() {
    final canvas = EditorCanvas(
      session: widget.session,
      edit: _working(),
      overlay: (context, viewport) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _shortSide.value = viewport.shortSide;
        });
        return MouseRegion(
          cursor: SystemMouseCursors.precise,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, viewport),
            onPointerMove: (e) => _move(e, viewport),
            onPointerUp: (e) => _up(e, keep: true),
            onPointerCancel: (e) => _up(e, keep: false),
          ),
        );
      },
    );
    if (_draw) return canvas;
    return Semantics(
      container: true,
      hint: 'Draw over areas to pixelate them',
      child: canvas,
    );
  }
}
