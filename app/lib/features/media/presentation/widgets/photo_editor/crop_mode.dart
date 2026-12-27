import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerScrollEvent;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// Finds the crop box's semantics node (tests).
const Key kCropRegionKey = ValueKey('crop-region');

/// Finds a corner handle (tests).
Key cropHandleKey(CropHandle handle) => ValueKey(('crop-handle', handle));

/// Finds an edge handle (tests).
Key cropEdgeKey(CropEdge edge) => ValueKey(('crop-edge', edge));

/// The Crop tool: the uncropped photo with the crop box, the shapes
/// `Original`, `Wide` and `Square`, and `Rotate`.
///
/// Changes stay in the mode's working edit until Done ([onDone]); Cancel and
/// system back ([onCancel], called by the host's `PopScope`) drop them. Drag
/// inside the box to pan the photo under it, pinch to zoom; drag a corner or
/// edge handle to resize (keeping the selected preset's shape). When a handle
/// drag ends the view eases so the box is centred and fits; that is a view
/// transform only, the box's fractions do not change.
class CropMode extends StatefulWidget {
  const CropMode({
    super.key,
    required this.session,
    required this.onDone,
    required this.onCancel,
  });

  final EditorSession session;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  /// How far one move / size action shifts the box (fraction of the photo).
  static const double actionStep = 0.05;

  @override
  State<CropMode> createState() => _CropModeState();
}

class _CropModeState extends State<CropMode>
    with SingleTickerProviderStateMixin {
  late PhotoEdit _edit = widget.session.edit;
  CropPreset _preset = CropPreset.original;

  /// The handles' touch target; half of it is kept free around the photo.
  static const double _target = AppSpacing.minTapTarget;
  static const _full = Rect.fromLTRB(0, 0, 1, 1);

  /// The part of the photo (in fractions) fitted in the area, eased from
  /// [_from] to [_to]. Never written into [_edit].
  Rect _from = _full;
  Rect _to = _full;
  late final AnimationController _ease = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: 1,
  )..addListener(() => setState(() {}));

  /// The box pan's last focal point, scale and finger count.
  Offset _last = Offset.zero;
  double _lastScale = 1;
  int _pointers = 0;

  @override
  void dispose() {
    _ease.dispose();
    super.dispose();
  }

  Rect get _view =>
      Rect.lerp(_from, _to, Curves.easeOut.transform(_ease.value))!;

  Rect get _box =>
      Rect.fromLTRB(_edit.left, _edit.top, _edit.right, _edit.bottom);

  /// The rotated photo's width / height.
  double get _aspect {
    final photo = widget.session.photo;
    if (photo == null) return 1;
    final (w, h) = (photo.width.toDouble(), photo.height.toDouble());
    return _edit.quarterTurns.isOdd ? h / w : w / h;
  }

  /// Holds the view where it is now (a gesture starts).
  void _holdView() {
    _ease.stop();
    _from = _to = _view;
  }

  void _easeView(Rect target) {
    _from = _view;
    _to = target;
    _ease.forward(from: 0);
  }

  void _setBox(CropFractions box) => setState(() => _edit = _edit.withBox(box));

  void _select(CropPreset preset) {
    setState(() {
      _preset = preset;
      _edit = _edit.withBox(
        fitPreset(preset.ratio, _aspect, around: _edit.box),
      );
    });
    _easeView(_full);
  }

  bool get _collage => _edit.layers.any((l) => l is CollageLayer);

  /// Turns the photo left and fits the selected preset on it again (the
  /// rotation starts the crop over; [_aspect] reads the new turns).
  void _rotate() {
    setState(() {
      _edit = _edit.rotatedLeft();
      _edit = _edit.withBox(fitPreset(_preset.ratio, _aspect));
      _ease.stop();
      _from = _to = _full;
    });
  }

  /// A semantics action: the box changes; the view widens if it left it.
  void _act(CropFractions box) {
    _setBox(box);
    if (_view.expandToInclude(_box) != _view) _easeView(_full);
  }

  /// The whole photo's rect in local pixels when [view] fills [inner].
  Rect _photoRect(Rect view, Rect inner) {
    final shown = Size(_aspect * view.width, view.height);
    final fitted = applyBoxFit(BoxFit.contain, shown, inner.size).destination;
    final visible = Alignment.center.inscribe(fitted, inner);
    final scale = visible.width / shown.width;
    return Rect.fromLTWH(
      visible.left - view.left * _aspect * scale,
      visible.top - view.top * scale,
      _aspect * scale,
      scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.session.photo != null;
    return EditorFrame(
      title: 'Crop',
      onCancel: widget.onCancel,
      onDone: () => widget.onDone(_edit),
      padStage: false,
      stage: ColoredBox(
        color: AppColors.photoBackground,
        child: LayoutBuilder(
          builder: (context, constraints) => _canvas(constraints.biggest),
        ),
      ),
      panel: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorSection(
            wide: wide,
            label: 'Shape',
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                for (final (preset, size) in const [
                  (CropPreset.original, Size(30, 22)),
                  (CropPreset.wide, Size(34, 19)),
                  (CropPreset.square, Size(24, 24)),
                ])
                  Expanded(
                    child: EditorChoice(
                      label: preset.label,
                      selected: preset == _preset,
                      onTap: ready ? () => _select(preset) : null,
                      height: 76,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: AppSpacing.sm,
                        children: [
                          Container(
                            width: size.width,
                            height: size.height,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: EditorColors.onButton,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          Text(
                            preset.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EditorColors.onButton,
                              fontSize: AppFontSize.caption,
                              fontWeight: AppTypeTokens.weightUi,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          EditorSection(
            wide: wide,
            child: EditorPill(
              label: 'Rotate',
              icon: DzIcons.rotate,
              stretch: true,
              // Not under a collage: its cells would be laid out again and
              // every layer would leave what it covers (see
              // PhotoEdit.rotatedLeft).
              onPressed: ready && !_collage ? _rotate : null,
            ),
          ),
          EditorHint(
            'Drag the photo to place it. Drag a corner to resize.',
            wide: wide,
          ),
        ],
      ),
    );
  }

  Widget _canvas(Size area) {
    final session = widget.session;
    final photo = session.photo;
    final inner = (Offset.zero & area).deflate(_target / 2);
    if (photo == null || inner.isEmpty) return const SizedBox.expand();
    final pr = _photoRect(_view, inner);
    final box = Rect.fromLTRB(
      pr.left + _edit.left * pr.width,
      pr.top + _edit.top * pr.height,
      pr.left + _edit.right * pr.width,
      pr.top + _edit.bottom * pr.height,
    );
    // The mosaic was made for the session's turns; a rotated preview would
    // place it wrongly, so it shows the blur redactions black instead.
    final sameTurns = _edit.quarterTurns == session.edit.quarterTurns;
    final ratio = _preset.ratio;

    // The handles are touch only: the region's actions stand in for them.
    Widget handle(Key key, Offset at, ValueChanged<Offset> drag) {
      return Positioned.fromRect(
        rect: Rect.fromCenter(center: at, width: _target, height: _target),
        child: ExcludeSemantics(
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (_) => _holdView(),
            onPanUpdate: (d) => drag(d.delta),
            onPanEnd: (_) => _easeView(_box),
          ),
        ),
      );
    }

    final step = CropMode.actionStep;
    final pctW = ((_edit.right - _edit.left) * 100).round();
    final pctH = ((_edit.bottom - _edit.top) * 100).round();
    return Stack(
      children: [
        Positioned.fromRect(
          rect: pr,
          // LayerPainter fills its clip white first: clip it to the photo.
          child: ClipRect(
            child: ExcludeSemantics(
              child: CustomPaint(
                size: pr.size,
                painter: LayerPainter(
                  photo: photo,
                  edit: _edit,
                  images: session.images,
                  mosaic: sameTurns ? session.mosaic : null,
                  mosaicAsBlack: !sameTurns,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _CropPainter(box))),
        ),
        Positioned.fromRect(
          rect: box,
          child: Semantics(
            key: kCropRegionKey,
            container: true,
            label: 'Crop region. Drag the corners to adjust.',
            value: '$pctW percent wide, $pctH percent tall',
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Move crop left'): () =>
                  _act(moveCrop(_edit.box, -step, 0)),
              const CustomSemanticsAction(label: 'Move crop right'): () =>
                  _act(moveCrop(_edit.box, step, 0)),
              const CustomSemanticsAction(label: 'Move crop up'): () =>
                  _act(moveCrop(_edit.box, 0, -step)),
              const CustomSemanticsAction(label: 'Move crop down'): () =>
                  _act(moveCrop(_edit.box, 0, step)),
              const CustomSemanticsAction(label: 'Larger crop'): () =>
                  _act(zoomCrop(_edit.box, 1 + step * 2)),
              const CustomSemanticsAction(label: 'Smaller crop'): () =>
                  _act(zoomCrop(_edit.box, 1 - step * 2)),
            },
            child: _boxGesture(pr),
          ),
        ),
        for (final (edge, at) in [
          (CropEdge.left, box.centerLeft),
          (CropEdge.top, box.topCenter),
          (CropEdge.right, box.centerRight),
          (CropEdge.bottom, box.bottomCenter),
        ])
          handle(cropEdgeKey(edge), at, (d) {
            final horizontal = edge == CropEdge.left || edge == CropEdge.right;
            _setBox(
              dragEdge(
                _edit.box,
                edge,
                horizontal ? d.dx / pr.width : d.dy / pr.height,
                ratio: ratio,
                photoAspect: _aspect,
              ),
            );
          }),
        for (final (corner, at) in [
          (CropHandle.topLeft, box.topLeft),
          (CropHandle.topRight, box.topRight),
          (CropHandle.bottomLeft, box.bottomLeft),
          (CropHandle.bottomRight, box.bottomRight),
        ])
          handle(cropHandleKey(corner), at, (d) {
            _setBox(
              dragHandle(
                _edit.box,
                corner,
                d.dx / pr.width,
                d.dy / pr.height,
                ratio: ratio,
                photoAspect: _aspect,
              ),
            );
          }),
      ],
    );
  }

  /// One finger pans the photo under the box (the box moves the other way in
  /// fractions, and the view with it, so the box stays put); a pinch or the
  /// mouse wheel resizes the box about its centre.
  Widget _boxGesture(Rect pr) {
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
          _setBox(zoomCrop(_edit.box, event.scrollDelta.dy > 0 ? 1.05 : 0.95));
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (d) {
          _holdView();
          _last = d.localFocalPoint;
          _lastScale = 1;
          _pointers = d.pointerCount;
        },
        onScaleUpdate: (d) {
          if (d.pointerCount != _pointers) {
            // A finger came or went: the focal point jumps, it is not a move.
            _pointers = d.pointerCount;
            _last = d.localFocalPoint;
            _lastScale = d.scale;
          }
          final delta = d.localFocalPoint - _last;
          _last = d.localFocalPoint;
          final before = _edit.box;
          var next = moveCrop(
            before,
            -delta.dx / pr.width,
            -delta.dy / pr.height,
          );
          _from = _to = _view.shift(
            Offset(next.left - before.left, next.top - before.top),
          );
          if (d.scale != _lastScale && d.pointerCount > 1) {
            // A pinch out shows less of the photo: the box shrinks.
            next = zoomCrop(next, _lastScale / d.scale);
          }
          _lastScale = d.scale;
          if (next != before) _setBox(next);
        },
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// The dimmed outside, the box's frame with a rule-of-thirds grid, and X's
/// white corner and edge marks.
class _CropPainter extends CustomPainter {
  const _CropPainter(this.rect);

  final Rect rect;

  static const _mark = 20.0;
  static const _thick = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(rect),
      Paint()..color = AppPalette.photoScrim,
    );
    const line = AppColors.onPhotoBackground;
    canvas.drawRect(
      rect,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final thin = Paint()
      ..color = line.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = rect.left + rect.width * i / 3;
      final y = rect.top + rect.height * i / 3;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), thin);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), thin);
    }
    final mark = Paint()
      ..color = line
      ..strokeWidth = _thick
      ..strokeCap = StrokeCap.square;
    final m = _mark.clamp(0.0, rect.shortestSide / 3);
    for (final (c, sx, sy) in [
      (rect.topLeft, 1.0, 1.0),
      (rect.topRight, -1.0, 1.0),
      (rect.bottomLeft, 1.0, -1.0),
      (rect.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(c, c + Offset(sx * m, 0), mark);
      canvas.drawLine(c, c + Offset(0, sy * m), mark);
    }
    for (final (c, horizontal) in [
      (rect.topCenter, true),
      (rect.bottomCenter, true),
      (rect.centerLeft, false),
      (rect.centerRight, false),
    ]) {
      final half = horizontal ? Offset(m / 2, 0) : Offset(0, m / 2);
      canvas.drawLine(c - half, c + half, mark);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.rect != rect;
}
