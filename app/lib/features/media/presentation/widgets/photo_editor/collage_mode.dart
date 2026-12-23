import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'collage_geometry.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// X's Collage screen: the edited photo in the first cell of a layout, a `+`
/// (`Add photo`) in each empty cell, `Divider colour` at the top left and
/// the five layouts along the bottom. Done ([onDone]) is enabled once every
/// cell has a photo; it replaces any earlier [CollageLayer] and shows the
/// whole photo again ([kFullCrop]). The other layers move with the picture
/// they are on into its new cell ([pinLayersToCollage]), in the preview
/// too. Which picture that is comes from the cell each layer recorded at
/// the last collage (a layer on the photo can lie over another cell, on
/// the part of the photo the cover crop cuts away), or, for a layer made,
/// or moved by hand, since, from the cell it lies in. So a redaction stays on what it hides;
/// it is dropped only with an added image the new layout leaves out. The
/// ✕ and system back ([onCancel]) drop the changes.
///
/// [pickImage] gives one shrunk image, or null (cancelled, failed, or a
/// pick already running; the host says why when it matters).
/// [onImageFailed] is called when a picked image cannot be shown; its cell
/// is emptied again.
class CollageMode extends StatefulWidget {
  const CollageMode({
    super.key,
    required this.session,
    required this.pickImage,
    required this.onImageFailed,
    required this.onDone,
    required this.onCancel,
  });

  final EditorSession session;
  final Future<Uint8List?> Function() pickImage;
  final VoidCallback onImageFailed;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  @override
  State<CollageMode> createState() => _CollageModeState();
}

class _CollageModeState extends State<CollageMode> {
  late final CollageLayer? _earlier = widget.session.edit.layers
      .whereType<CollageLayer>()
      .firstOrNull;

  late CollageLayout _layout = _earlier?.layout ?? CollageLayout.values.first;
  late int _divider = _earlier?.dividerColor ?? kEditorPalette.first.argb;

  /// The images of cells 2..n; null where a cell is still empty.
  late List<Uint8List?> _slots = _fit(_earlier?.images ?? const [], _layout);

  /// The images picked here, decoded for the preview. Ours: disposed with
  /// the state.
  final LayerImages _decoded = LinkedHashMap.identity();

  bool _palette = false;
  bool _disposed = false;

  static final _log = Logger('media.photo_editor');

  /// Shown in an empty cell (X's dark grey) until a photo fills it.
  static const _empty = AppPhotoEditor.emptyCell;

  /// Stands in for an empty cell's image: it is never decoded, so the cell
  /// is left for the `+`.
  static final _none = Uint8List(0);

  /// [images], in order, in the cells of [layout]; extras are dropped.
  static List<Uint8List?> _fit(List<Uint8List?> images, CollageLayout layout) {
    final kept = images.whereType<Uint8List>().take(layout.cells - 1).toList();
    return [...kept, for (var i = kept.length; i < layout.cells - 1; i++) null];
  }

  int? get _dividerIndex {
    final i = kEditorPalette.indexWhere((c) => c.argb == _divider);
    return i < 0 ? null : i;
  }

  bool get _full => _slots.every((s) => s != null);

  /// Every earlier image still in a cell has a known size, so the layers on
  /// it can follow it (until then Done waits; see [pinLayersToCollage]).
  bool get _sizesKnown =>
      _earlier?.images.every(
        (image) =>
            !_slots.any((s) => identical(s, image)) ||
            _imageSize(image) != null,
      ) ??
      true;

  /// A picked image's pixel size, once it is decoded (here or by the
  /// session).
  Size? _imageSize(Uint8List bytes) {
    final image = _decoded[bytes] ?? widget.session.images[bytes];
    return image == null
        ? null
        : Size(image.width.toDouble(), image.height.toDouble());
  }

  /// The canvas: the photo's rotated size.
  Size? get _canvas {
    final photo = widget.session.photo;
    // Unreachable: the shell opens Collage only once the photo is decoded,
    // and the session keeps it until it is disposed.
    assert(photo != null, 'Collage opened before the photo was decoded');
    if (photo == null) return null;
    final (w, h) = (photo.width.toDouble(), photo.height.toDouble());
    return widget.session.edit.quarterTurns.isOdd ? Size(h, w) : Size(w, h);
  }

  PhotoEdit _working(List<Uint8List> images) {
    final edit = widget.session.edit;
    final canvas = _canvas;
    return edit.withLook(
      box: kFullCrop,
      layers: [
        if (canvas == null)
          ...edit.layers.where((l) => l is! CollageLayer)
        else
          ...pinLayersToCollage(
            edit.layers,
            size: canvas,
            from: _earlier,
            to: _layout,
            images: _slots,
            imageSize: _imageSize,
          ),
        CollageLayer(layout: _layout, dividerColor: _divider, images: images),
      ],
    );
  }

  void _done() {
    if (!_full || !_sizesKnown) return;
    widget.onDone(_working(_slots.cast<Uint8List>()));
  }

  void _choose(CollageLayout layout) => setState(() {
    _layout = layout;
    _slots = _fit(_slots, layout);
  });

  Future<void> _pick(int slot) async {
    final bytes = await widget.pickImage();
    if (bytes == null || !mounted) return;
    // The layout may have changed while the picker was open.
    if (slot >= _slots.length || _slots[slot] != null) return;
    setState(() => _slots[slot] = bytes);
    try {
      final images = await decodeLayerImages([PhotoLayer(bytes)]);
      if (_disposed) {
        for (final image in images.values) {
          image.dispose();
        }
        return;
      }
      setState(() => _decoded.addAll(images));
    } catch (error, stack) {
      _log.warning('could not show a photo added to the collage', error, stack);
      if (!mounted) return;
      // Its cell is emptied, so Done cannot apply an image that won't draw.
      final i = _slots.indexWhere((s) => identical(s, bytes));
      if (i >= 0) setState(() => _slots[i] = null);
      widget.onImageFailed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final image in _decoded.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final LayerImages images = LinkedHashMap.identity()
      ..addAll(widget.session.images)
      ..addAll(_decoded);
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(
            leading: [
              EditorRoundButton(
                icon: Icons.close,
                label: 'Cancel',
                onPressed: widget.onCancel,
              ),
            ],
            title: 'Collage',
            actionLabel: 'Done',
            onAction: _full && _sizesKnown ? _done : null,
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: EditorCanvas(
                      session: widget.session,
                      edit: _working([for (final s in _slots) s ?? _none]),
                      images: images,
                      overlay: (context, viewport) => _cells(viewport),
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  bottom: 8,
                  width: 44,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _palette
                        ? PaletteRail(
                            selected: _dividerIndex,
                            onSelected: (i) => setState(
                              () => _divider = kEditorPalette[i].argb,
                            ),
                            onClose: () => setState(() => _palette = false),
                          )
                        : _DividerButton(
                            onTap: () => setState(() => _palette = true),
                          ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final layout in CollageLayout.values)
                    Flexible(
                      child: _LayoutButton(
                        layout: layout,
                        selected: layout == _layout,
                        onTap: () => _choose(layout),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A `+` over each empty cell.
  Widget _cells(EditorViewport viewport) {
    final pr = viewport.photoRect;
    final cells = collageCells(_layout, pr.size);
    return Stack(
      children: [
        for (final (i, slot) in _slots.indexed)
          if (slot == null)
            Positioned.fromRect(
              rect: cells[i + 1].shift(pr.topLeft),
              child: Semantics(
                button: true,
                label: 'Add photo',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(i),
                  child: const ColoredBox(
                    color: _empty,
                    child: Center(
                      child: Icon(
                        Icons.add,
                        size: 40,
                        color: AppPhotoEditor.emptyCellIcon,
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

/// `Divider colour`: X's colour wheel, ringed white.
class _DividerButton extends StatelessWidget {
  const _DividerButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Divider colour',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: 'Divider colour',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: EditorColors.onButton, width: 2),
                  gradient: AppGradients.colourWheel(
                    colors: [
                      for (final c in kEditorPalette.skip(2)) Color(c.argb),
                      Color(kEditorPalette[2].argb),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One layout: a small drawing of its cells, white and ringed when chosen.
class _LayoutButton extends StatelessWidget {
  const _LayoutButton({
    required this.layout,
    required this.selected,
    required this.onTap,
  });

  final CollageLayout layout;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: layout.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            width: 60,
            height: 60,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              border: Border.all(
                color: selected ? EditorColors.onButton : EditorColors.button,
                width: selected ? 3 : 2,
              ),
            ),
            child: CustomPaint(
              painter: _LayoutIcon(layout: layout, selected: selected),
            ),
          ),
        ),
      ),
    );
  }
}

class _LayoutIcon extends CustomPainter {
  const _LayoutIcon({required this.layout, required this.selected});

  final CollageLayout layout;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()
      ..color = selected ? EditorColors.onButton : AppPhotoEditor.layoutIcon;
    // Hairline gaps between the cells, whatever the icon's size.
    final gap = math.max(0.5, size.shortestSide * 0.02);
    for (final cell in collageCells(layout, size)) {
      canvas.drawRect(cell.deflate(gap), fill);
    }
  }

  @override
  bool shouldRepaint(_LayoutIcon old) =>
      old.layout != layout || old.selected != selected;
}
