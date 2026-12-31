import '../../../../../core/theme/app_theme.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../domain/photo_edit.dart';
import '../../../domain/photo_look.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'editor_session.dart';

/// The Filters tool: the photo, previewed live, the `Intensity` slider (for
/// any filter but None) and the 15 [PhotoFilter]s, each a thumbnail of the
/// photo in that filter: a row that scrolls on a phone, three across beside
/// the picture. Choosing a new filter puts the intensity back to 1. Done
/// ([onDone]) applies it; Cancel and system back ([onCancel]) drop it.
class FiltersMode extends StatefulWidget {
  const FiltersMode({
    super.key,
    required this.session,
    required this.onDone,
    required this.onCancel,
  });

  final EditorSession session;
  final ValueChanged<PhotoEdit> onDone;
  final VoidCallback onCancel;

  @override
  State<FiltersMode> createState() => _FiltersModeState();
}

class _FiltersModeState extends State<FiltersMode> {
  late PhotoFilter _filter = widget.session.edit.filter;
  late double _intensity = widget.session.edit.filterIntensity;

  /// One small copy of the photo that every thumbnail filters (never the
  /// full-size photo 15 times). Ours: disposed with the state.
  late final ui.Image? _thumb = _downscale(widget.session.photo);

  final _selectedKey = GlobalKey();

  /// The thumbnail copy's shorter side, at most (logical px).
  static const double _thumbSide = 96;

  /// A thumbnail tile's size.
  static const double _tile = 72;

  @override
  void initState() {
    super.initState();
    // A filter chosen earlier may sit past the right edge.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final selected = _selectedKey.currentContext;
      if (selected != null && selected.mounted) {
        Scrollable.ensureVisible(selected, alignment: 0.5);
      }
    });
  }

  @override
  void dispose() {
    _thumb?.dispose();
    super.dispose();
  }

  static ui.Image? _downscale(ui.Image? photo) {
    if (photo == null) return null;
    final short = math.min(photo.width, photo.height);
    final scale = math.min(1.0, _thumbSide / math.max(1, short));
    final width = math.max(1, (photo.width * scale).round());
    final height = math.max(1, (photo.height * scale).round());
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      photo,
      Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  PhotoEdit _working() => widget.session.edit.withLook(
    filter: _filter,
    filterIntensity: _intensity,
  );

  void _choose(PhotoFilter filter) {
    if (filter == _filter) return;
    setState(() {
      _filter = filter;
      _intensity = 1;
    });
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Filters',
    onCancel: widget.onCancel,
    onDone: () => widget.onDone(_working()),
    stage: EditorCanvas(session: widget.session, edit: _working()),
    panel: (context, wide) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_filter != PhotoFilter.none)
          EditorSection(
            wide: wide,
            label: 'Intensity',
            labelSpoken: false,
            value: '${(_intensity * 100).round()}',
            labelOnPhone: true,
            child: EditorSizeSlider(
              value: _intensity,
              min: 0,
              max: 1,
              label: 'Intensity',
              onChanged: (value) => setState(() => _intensity = value),
            ),
          ),
        if (wide)
          LayoutBuilder(
            builder: (context, box) => Wrap(
              runSpacing: AppSpacing.smd,
              children: [
                for (final filter in PhotoFilter.values)
                  _tileOf(filter, box.maxWidth / 3 - 0.01, _tile),
              ],
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.smd),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final filter in PhotoFilter.values)
                  _tileOf(filter, _tile + 14, _tile),
              ],
            ),
          ),
      ],
    ),
  );

  /// One filter in a [width] wide place, its picture [height] tall.
  Widget _tileOf(PhotoFilter filter, double width, double height) {
    final selected = filter == _filter;
    final thumb = _thumb;
    return Semantics(
      key: selected ? _selectedKey : null,
      button: true,
      selected: selected,
      label: filter.label,
      onTap: () => _choose(filter),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choose(filter),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: SizedBox(
            width: width - 8,
            child: Column(
              children: [
                Container(
                  width: width - 8,
                  height: height + 6,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.thumb),
                    border: Border.all(
                      color: selected
                          ? EditorColors.accent
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                    child: thumb == null
                        ? const ColoredBox(color: EditorColors.button)
                        : ColorFiltered(
                            colorFilter: ColorFilter.matrix(
                              filter.matrix(
                                widget.session.edit.enhance,
                                intensity: 1,
                              ),
                            ),
                            child: RotatedBox(
                              quarterTurns: widget.session.edit.quarterTurns,
                              child: RawImage(image: thumb, fit: BoxFit.cover),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  filter.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected
                        ? EditorColors.onButton
                        : EditorColors.label.withValues(alpha: 0.8),
                    fontSize: AppFontSize.caption,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
