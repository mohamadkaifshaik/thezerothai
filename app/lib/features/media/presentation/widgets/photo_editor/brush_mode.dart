import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';

/// Which brush [BrushMode] is: X's Draw or Blur.
enum BrushKind { draw, blur }

/// X's Draw and Blur screens: the photo, drawn on with one finger, and the
/// brush controls down the left.
///
/// Draw paints [StrokeLayer]s in the `Brush colour` (Red at first) or, with
/// `Eraser` on, erases earlier strokes; Blur paints [PixelateStroke]s.
/// `Undo` takes back the newest stroke of this visit. The strokes paint
/// live, through the same painter as the flattened PNG, and join the edit
/// only on Done ([onDone]). X has no ✕ here: system back ([onCancel], called
/// by the host's `PopScope`) drops them.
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
  /// The strokes added in this visit, oldest first.
  final _strokes = <EditLayer>[];

  /// The stroke under the finger: its pointer, its points and the last
  /// point's local position (for the spacing).
  int? _pointer;
  final _points = <LayerPoint>[];
  Offset _last = Offset.zero;

  bool _eraser = false;
  bool _palette = false;
  int _color = _red;
  late double _width = _sizes.initial;

  static const _red = 0xffff3b30;

  /// Points closer than this to the last one (logical px) are skipped.
  static const double _spacing = 1.5;

  /// The rail's width and its top button.
  static const double _rail = 44;

  /// The slider's longest length.
  static const double _sliderMax = 240;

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

  /// The session's edit with this visit's strokes, and the one being drawn.
  PhotoEdit _working() {
    final edit = widget.session.edit;
    return edit.withLook(
      layers: [
        ...edit.layers,
        ..._strokes,
        if (_pointer != null) _layerOf(_points),
      ],
    );
  }

  /// The visible (cropped) photo in the canvas's local pixels.
  Rect _visible(EditorViewport viewport) {
    final pr = viewport.photoRect;
    final edit = widget.session.edit;
    return Rect.fromLTRB(
      pr.left + edit.left * pr.width,
      pr.top + edit.top * pr.height,
      pr.left + edit.right * pr.width,
      pr.top + edit.bottom * pr.height,
    );
  }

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
      if (keep) _strokes.add(_layerOf(_points));
      _pointer = null;
      _points.clear();
    });
  }

  void _undo() => setState(_strokes.removeLast);

  void _done() {
    final edit = widget.session.edit;
    widget.onDone(edit.withLook(layers: [...edit.layers, ..._strokes]));
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(
            leading: [
              if (_strokes.isNotEmpty)
                EditorRoundButton(
                  icon: Icons.undo,
                  label: 'Undo',
                  onPressed: _undo,
                ),
              if (_draw)
                EditorRoundButton(
                  icon: Icons.auto_fix_normal,
                  label: 'Eraser',
                  selected: _eraser,
                  onPressed: () => setState(() => _eraser = !_eraser),
                ),
            ],
            title: _draw ? 'Draw' : 'Blur',
            actionLabel: 'Done',
            onAction: _done,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final rail = math.max(0.0, constraints.maxHeight - 16);
                return Stack(
                  children: [
                    Positioned.fill(child: _canvas()),
                    Positioned(
                      left: 8,
                      top: 8,
                      width: _rail,
                      height: rail,
                      child: _palette ? _colours() : _controls(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// The photo with the strokes, taking one finger anywhere on the visible
  /// photo.
  Widget _canvas() {
    final canvas = EditorCanvas(
      session: widget.session,
      edit: _working(),
      overlay: (context, viewport) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _down(e, viewport),
        onPointerMove: (e) => _move(e, viewport),
        onPointerUp: (e) => _up(e, keep: true),
        onPointerCancel: (e) => _up(e, keep: false),
      ),
    );
    if (_draw) return canvas;
    return Semantics(
      container: true,
      hint: 'Draw over areas to pixelate them',
      child: canvas,
    );
  }

  Widget _colours() {
    final i = kEditorPalette.indexWhere((c) => c.argb == _color);
    return PaletteRail(
      selected: i < 0 ? null : i,
      onSelected: (i) => setState(() => _color = kEditorPalette[i].argb),
      onClose: () => setState(() => _palette = false),
    );
  }

  /// Draw's `Brush colour` above the tapered size; Blur's plain size.
  Widget _controls() {
    final sizes = _sizes;
    return Column(
      children: [
        if (_draw) ...[
          _ColourButton(
            color: Color(_color),
            onTap: () => setState(() => _palette = true),
          ),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: _rail + 16),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _sliderMax),
            child: EditorSizeSlider(
              value: _width,
              min: sizes.min,
              max: sizes.max,
              label: 'Brush size',
              tapered: _draw,
              onChanged: (v) => setState(() => _width = v),
            ),
          ),
        ),
      ],
    );
  }
}

/// `Brush colour`: a 44 dp touch target round a 34 dp circle of the current
/// colour.
class _ColourButton extends StatelessWidget {
  const _ColourButton({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Brush colour',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: 'Brush colour',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  border: Border.all(color: EditorColors.onButton, width: 2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
