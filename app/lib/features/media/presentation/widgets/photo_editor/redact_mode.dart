import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';

/// X's Redact screen: drag over the photo to draw a [RedactBox]; tap a box to
/// take it away. `Blur | Black box` at the bottom sets how every box is drawn
/// ([PhotoEdit.redactStyle]). The boxes paint live and join the edit only on
/// Done ([onDone]). X has no ✕ here: system back ([onCancel], called by the
/// host's `PopScope`) drops them.
class RedactMode extends StatefulWidget {
  const RedactMode({
    super.key,
    required this.session,
    required this.onDone,
    required this.onCancel,
  });

  final EditorSession session;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  @override
  State<RedactMode> createState() => _RedactModeState();
}

class _RedactModeState extends State<RedactMode> {
  late List<EditLayer> _layers = widget.session.edit.layers;
  late RedactStyle _style = widget.session.edit.redactStyle;

  /// The drag in progress: where it started and where the finger is, in
  /// fractions of the uncropped photo.
  Offset? _from;
  Offset _to = Offset.zero;

  /// A box's smallest side, as a fraction of the photo.
  static const double _minSide = 0.02;

  PhotoEdit get _base => widget.session.edit;

  PhotoEdit _working() => _base.withLook(
    layers: [..._layers, if (_from != null) _boxOf(_from!, _to)],
    redactStyle: _style,
  );

  /// The visible (cropped) photo in the canvas's local pixels.
  Rect _visible(EditorViewport viewport) {
    final pr = viewport.photoRect;
    return Rect.fromLTRB(
      pr.left + _base.left * pr.width,
      pr.top + _base.top * pr.height,
      pr.left + _base.right * pr.width,
      pr.top + _base.bottom * pr.height,
    );
  }

  /// The point under [local], kept inside the crop.
  Offset _at(EditorViewport viewport, Offset local) {
    final p = viewport.toPhoto(local);
    return Offset(
      p.dx.clamp(_base.left, _base.right),
      p.dy.clamp(_base.top, _base.bottom),
    );
  }

  /// The box between [a] and [b], each side at least [_minSide] (grown about
  /// its centre, kept inside the photo).
  static RedactBox _boxOf(Offset a, Offset b) {
    (double, double) side(double p, double q) {
      var lo = math.min(p, q);
      var hi = math.max(p, q);
      if (hi - lo < _minSide) {
        final centre = (lo + hi) / 2;
        lo = (centre - _minSide / 2).clamp(0.0, 1 - _minSide);
        hi = lo + _minSide;
      }
      return (lo, hi);
    }

    final (left, right) = side(a.dx, b.dx);
    final (top, bottom) = side(a.dy, b.dy);
    return RedactBox(left, top, right, bottom);
  }

  void _start(DragStartDetails details, EditorViewport viewport) {
    if (!_visible(viewport).contains(details.localPosition)) return;
    final at = _at(viewport, details.localPosition);
    setState(() {
      _from = at;
      _to = at;
    });
  }

  void _update(DragUpdateDetails details, EditorViewport viewport) {
    if (_from == null) return;
    setState(() => _to = _at(viewport, details.localPosition));
  }

  void _end() {
    final from = _from;
    if (from == null) return;
    setState(() {
      _layers = [..._layers, _boxOf(from, _to)];
      _from = null;
    });
  }

  /// Takes away the topmost box under the tap, if any.
  void _tap(TapUpDetails details, EditorViewport viewport) {
    if (!_visible(viewport).contains(details.localPosition)) return;
    final p = viewport.toPhoto(details.localPosition);
    final i = _layers.lastIndexWhere(
      (l) =>
          l is RedactBox &&
          p.dx >= l.left &&
          p.dx <= l.right &&
          p.dy >= l.top &&
          p.dy <= l.bottom,
    );
    if (i < 0) return;
    setState(() => _layers = [..._layers]..removeAt(i));
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(
            title: 'Redact',
            actionLabel: 'Done',
            onAction: () => widget.onDone(
              _base.withLook(layers: _layers, redactStyle: _style),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: EditorCanvas(
                session: widget.session,
                edit: _working(),
                overlay: (context, viewport) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onTapUp: (d) => _tap(d, viewport),
                  onPanStart: (d) => _start(d, viewport),
                  onPanUpdate: (d) => _update(d, viewport),
                  onPanEnd: (_) => _end(),
                  onPanCancel: () => setState(() => _from = null),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(
                // Shrinks on a narrow phone at a large text scale.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _StyleSwitch(
                    style: _style,
                    onChanged: (style) => setState(() => _style = style),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// X's `Blur | Black box` pill: the chosen half white with black text.
class _StyleSwitch extends StatelessWidget {
  const _StyleSwitch({required this.style, required this.onChanged});

  final RedactStyle style;
  final ValueChanged<RedactStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(
        color: EditorColors.button,
        shape: StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in const [
            (RedactStyle.blur, 'Blur'),
            (RedactStyle.box, 'Black box'),
          ])
            _segment(value, label),
        ],
      ),
    );
  }

  Widget _segment(RedactStyle value, String label) {
    final selected = value == style;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: selected ? EditorColors.onButton : Colors.transparent,
            shape: const StadiumBorder(),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: selected ? EditorColors.background : EditorColors.onButton,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
