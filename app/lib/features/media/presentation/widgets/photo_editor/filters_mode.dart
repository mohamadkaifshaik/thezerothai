import '../../../../../core/theme/app_theme.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../domain/photo_edit.dart';
import '../../../domain/photo_look.dart';
import 'editor_canvas.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';

/// X's Filters screen: the photo, previewed live, over the `Intensity`
/// slider (for any filter but None) and a row of the 15 [PhotoFilter]s, each
/// a thumbnail of the photo in that filter. Choosing a new filter puts the
/// intensity back to 1. Done ([onDone]) applies it; X has no ✕ here, and
/// system back ([onCancel], called by the host's `PopScope`) drops it.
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
  static const double _tile = 64;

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
  Widget build(BuildContext context) {
    return ColoredBox(
      color: EditorColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTopBar(
            title: 'Filters',
            actionLabel: 'Done',
            onAction: () => widget.onDone(_working()),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: EditorCanvas(session: widget.session, edit: _working()),
            ),
          ),
          if (_filter != PhotoFilter.none) _intensitySlider(),
          SafeArea(
            top: false,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final filter in PhotoFilter.values) _tileOf(filter),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intensitySlider() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      // One control: the slider, named by its text.
      child: MergeSemantics(
        child: Row(
          children: [
            const Text(
              'Intensity',
              style: TextStyle(
                color: EditorColors.onButton,
                fontSize: AppFontSize.body,
              ),
            ),
            Expanded(
              child: Slider(
                value: _intensity,
                onChanged: (value) => setState(() => _intensity = value),
                activeColor: EditorColors.accent,
                inactiveColor: EditorColors.button,
                thumbColor: EditorColors.onButton,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tileOf(PhotoFilter filter) {
    final selected = filter == _filter;
    final thumb = _thumb;
    return Semantics(
      key: selected ? _selectedKey : null,
      button: true,
      selected: selected,
      label: filter.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choose(filter),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SizedBox(
            width: _tile + 6,
            child: Column(
              children: [
                Container(
                  width: _tile + 6,
                  height: _tile + 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected
                          ? EditorColors.accent
                          : Colors.transparent,
                      width: 3,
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
                const SizedBox(height: 4),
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
