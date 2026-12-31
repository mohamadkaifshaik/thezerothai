import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'collage_geometry.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// The Collage tool: the edited photo in the first cell of a layout, a `+`
/// (`Add photo`) in each empty cell, the five layouts and the divider's
/// colours. Done ([onDone]) is enabled once every cell has a photo (a line
/// says how many are missing); it replaces any earlier [CollageLayer] and shows the
/// whole photo again ([kFullCrop]). The other layers move with the picture
/// they are on into its new cell ([pinLayersToCollage]), in the preview
/// too. Which picture that is comes from the cell each layer recorded at
/// the last collage (a layer on the photo can lie over another cell, on
/// the part of the photo the cover crop cuts away), or, for a layer made,
/// or moved by hand, since, from the cell it lies in. So a redaction stays on what it hides;
/// it is dropped only with an added image the new layout leaves out. Cancel
/// and system back ([onCancel]) drop the changes.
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
    final missing = _slots.where((s) => s == null).length;
    return EditorFrame(
      title: 'Collage',
      onCancel: widget.onCancel,
      onDone: _full && _sizesKnown ? _done : null,
      stage: EditorCanvas(
        session: widget.session,
        edit: _working([for (final s in _slots) s ?? _none]),
        images: images,
        overlay: (context, viewport) => _cells(viewport),
      ),
      panel: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorSection(
            wide: wide,
            label: 'Layout',
            child: LayoutBuilder(
              builder: (context, box) {
                const gap = 10.0;
                final across = wide ? 3 : CollageLayout.values.length;
                final width = (box.maxWidth - gap * (across - 1)) / across;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final layout in CollageLayout.values)
                      SizedBox(
                        width: width - 0.01,
                        child: EditorChoice(
                          label: layout.label,
                          selected: layout == _layout,
                          onTap: () => _choose(layout),
                          height: 62,
                          child: CustomPaint(
                            size: const Size.square(34),
                            painter: _LayoutIcon(
                              layout: layout,
                              selected: layout == _layout,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          EditorSection(
            wide: wide,
            label: 'Divider colour',
            labelSpoken: false,
            labelOnPhone: true,
            inset: false,
            child: EditorSwatches(
              label: 'Divider colour',
              wide: wide,
              selected: _divider,
              onSelected: (argb) => setState(() => _divider = argb),
            ),
          ),
          if (missing > 0)
            EditorHint(
              'Add $missing more ${missing == 1 ? 'photo' : 'photos'} to '
              'finish.',
              wide: wide,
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
                onTap: () => _pick(i),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(i),
                  child: const ColoredBox(
                    color: _empty,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DzIcon(
                            DzIcons.plus,
                            size: 40,
                            color: AppPhotoEditor.emptyCellIcon,
                          ),
                          Text(
                            'Add photo',
                            style: TextStyle(
                              color: EditorColors.label,
                              fontSize: AppFontSize.label,
                              fontWeight: AppTypeTokens.weightUi,
                            ),
                          ),
                        ],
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

/// A small drawing of a layout's cells, white when it is chosen.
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
