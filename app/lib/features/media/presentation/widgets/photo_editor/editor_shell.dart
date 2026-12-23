import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../data/image/image_picker_service.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import '../../../domain/processed_image.dart';
import '../photo_editor.dart' show PhotoEditResult;
import 'alt_text_mode.dart';
import 'brush_mode.dart';
import 'canvas_items.dart';
import 'collage_mode.dart';
import 'crop_mode.dart';
import 'editor_chrome.dart';
import 'editor_session.dart';
import 'editor_controls.dart';
import 'editor_frame.dart';
import 'enhance_mode.dart';
import 'filters_mode.dart';
import 'redact_mode.dart';
import 'text_mode.dart';

/// X's `Discard edits?` prompt: true for `Discard`, false for
/// `Keep editing` or a dismiss.
Future<bool> confirmDiscardEdits(BuildContext context) async {
  return showAppAlertConfirm(
    context,
    title: 'Discard edits?',
    confirmLabel: 'Discard',
    cancelLabel: 'Keep editing',
    destructive: true,
  );
}

/// The editor's screens: the main one and one per tool.
enum EditorMode {
  main,
  crop,
  text,
  draw,
  blur,
  redact,
  filters,
  enhance,
  altText,
  collage,
}

/// The editor around [session]: the main screen (✕, `Edit image`, Next, the
/// photo and all its tools) and the tool modes over it.
///
/// Each mode widget takes a required `session`, `onDone` (the new
/// [PhotoEdit]) and `onCancel`; its Done goes through [EditorSession.apply]
/// back to the main screen, and system back cancels it. On a wide window the
/// tools stay beside an open one ([EditorHost]): choosing another keeps the
/// open one's changes first. On the main screen the ✕ and system back close
/// at once when nothing changed, and otherwise ask `Discard edits?`.
class EditorShell extends StatefulWidget {
  const EditorShell({
    super.key,
    required this.session,
    this.warning,
    this.onSaveToGallery,
    required this.picker,
  });

  final EditorSession session;

  /// The unusual-shape line, shown under the top bar.
  final String? warning;

  /// Saves a copy; null where the device cannot.
  final Future<void> Function(PhotoEdit)? onSaveToGallery;

  /// Picks the images of Add photo and Collage.
  final ImagePickerService picker;

  @override
  State<EditorShell> createState() => _EditorShellState();
}

class _EditorShellState extends State<EditorShell> {
  EditorMode _mode = EditorMode.main;
  bool _finishing = false;

  /// Save to gallery is running; another tap is ignored.
  bool _saving = false;

  /// A pick for Add photo or Collage is running; another is ignored. On the
  /// main screen the tools are off meanwhile, so Add photo's result always
  /// lands there.
  bool _picking = false;

  /// The description as typed on the main screen is too long to keep.
  bool _altTooLong = false;

  /// The description on the main screen of a wide window.
  late final _alt = TextEditingController(text: _session.alt);

  /// The text Text mode edits (its index in the layers); null adds one.
  int? _editingText;

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  static final _log = Logger('media.photo_editor');

  EditorSession get _session => widget.session;

  @override
  void dispose() {
    _alt.dispose();
    super.dispose();
  }

  void _toMain() => setState(() {
    _mode = EditorMode.main;
    _editingText = null;
  });

  void _setAlt(String text) {
    _session.setAlt(text);
    _alt.text = text;
    _altTooLong = false;
  }

  void _open(EditorMode mode) {
    if (_picking) return;
    setState(() => _mode = mode);
  }

  void _editText(int index) {
    if (_picking) return;
    setState(() {
      _mode = EditorMode.text;
      _editingText = index;
    });
  }

  /// What [mode]'s ✕ does, and system back while it is open. Every mode
  /// keeps its changes to itself until Done, so leaving one discards them.
  VoidCallback _cancelOf(EditorMode mode) => switch (mode) {
    EditorMode.main => _close,
    _ => _toMain,
  };

  void _back() {
    // Next is flattening; it pops the route itself.
    if (_finishing) return;
    _cancelOf(_mode)();
  }

  /// [ask] even when the photo itself is unchanged: an open tool has changes
  /// that could not be kept.
  Future<void> _close({bool ask = false}) async {
    if (_finishing) return;
    if (!_session.changed && !_altTooLong && !ask) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await confirmDiscardEdits(context);
    if (discard && mounted) Navigator.of(context).pop();
  }

  Future<void> _next() async {
    // Two taps in one frame must not finish, and pop, twice.
    if (_finishing) return;
    setState(() => _finishing = true);
    try {
      final edit = await _session.finish();
      if (!mounted) return;
      Navigator.of(context)
          .pop(PhotoEditResult(edit: edit, altText: _session.alt));
    } catch (error, stack) {
      _log.warning('could not flatten the photo edit', error, stack);
      if (!mounted) return;
      setState(() => _finishing = false);
      _messenger.currentState?.showAppSnack(
        "Couldn't apply the edits. Try again.",
      );
    }
  }

  /// The tools, for the phone's grid and the wide window's rail. While one is
  /// open the others first keep its changes ([finish]; null when they cannot
  /// be kept yet).
  List<EditorTool> _tools({VoidCallback? finish, required bool save}) {
    final main = _mode == EditorMode.main;
    final usable =
        !_finishing && !_picking && _session.ready && (main || finish != null);
    EditorTool tool(IconData icon, String label, EditorMode mode) => EditorTool(
      icon: icon,
      label: label,
      selected: _mode == mode,
      onPressed: usable && _mode != mode
          ? () {
              finish?.call();
              _open(mode);
            }
          : null,
    );
    return [
      tool(Icons.crop, 'Crop', EditorMode.crop),
      tool(Icons.text_fields, 'Text', EditorMode.text),
      tool(Icons.draw_outlined, 'Draw', EditorMode.draw),
      tool(Icons.blur_on, 'Blur', EditorMode.blur),
      tool(Icons.visibility_off_outlined, 'Redact', EditorMode.redact),
      tool(Icons.auto_awesome, 'Enhance', EditorMode.enhance),
      tool(Icons.tune, 'Filters', EditorMode.filters),
      tool(Icons.closed_caption_outlined, 'Alt text', EditorMode.altText),
      EditorTool(
        icon: Icons.add_photo_alternate_outlined,
        label: 'Add photo',
        onPressed: usable
            ? () {
                finish?.call();
                unawaited(_addPhoto());
              }
            : null,
      ),
      tool(Icons.grid_view, 'Collage', EditorMode.collage),
      if (save && widget.onSaveToGallery != null)
        EditorTool(
          icon: Icons.download_outlined,
          label: 'Save',
          onPressed: usable ? _saveToGallery : null,
        ),
    ];
  }

  /// One image from the picker, shrunk to embed (Add photo, a collage cell).
  /// Null when the pick is cancelled, when another pick is still running, or
  /// when it fails; a failure shows `Can't use that photo.`
  Future<Uint8List?> _pickEmbedded() async {
    if (_picking) return null;
    setState(() => _picking = true);
    try {
      final picked = await widget.picker.pickImages(limit: 1);
      if (picked.isEmpty) return null;
      return await shrinkEmbeddedImage(picked.first);
    } on UnsupportedImageException {
      _cantUse();
      return null;
    } catch (error, stack) {
      _log.warning('could not pick a photo to add', error, stack);
      _cantUse();
      return null;
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _cantUse() {
    if (!mounted) return;
    _messenger.currentState?.showAppSnack("Can't use that photo.");
  }

  /// Add photo: the picked image, 0.4 of the photo's shorter side, in
  /// the middle of what the crop shows.
  Future<void> _addPhoto() async {
    final bytes = await _pickEmbedded();
    if (bytes == null || !mounted) return;
    if (_mode != EditorMode.main || _finishing) return;
    final edit = _session.edit;
    _session.apply(
      edit.withLook(
        layers: [
          ...edit.layers,
          PhotoLayer(
            bytes,
            x: (edit.left + edit.right) / 2,
            y: (edit.top + edit.bottom) / 2,
            size: 0.4,
          ),
        ],
      ),
    );
  }

  /// Saves a copy of the edit so far; the editor stays open, as in X.
  Future<void> _saveToGallery() async {
    final save = widget.onSaveToGallery;
    if (save == null || _saving) return;
    _saving = true;
    var message = 'Saved to gallery.';
    try {
      await save(await _session.finish());
    } catch (error, stack) {
      _log.warning('could not save the photo to the gallery', error, stack);
      message = 'Could not save the photo to your gallery.';
    } finally {
      _saving = false;
    }
    if (!mounted) return;
    _messenger.currentState?.showAppSnack(message);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _back();
      },
      // Its own messenger, so the editor's messages show over it.
      child: ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
          backgroundColor: EditorColors.background,
          resizeToAvoidBottomInset: false,
          body: ListenableBuilder(
            listenable: _session,
            builder: (context, _) => EditorHost(
              title: 'Edit image',
              onClose: (finish) {
                finish?.call();
                unawaited(_close(ask: finish == null));
              },
              toolsWith: (finish) => _tools(finish: finish, save: false),
              onSave: widget.onSaveToGallery == null
                  ? null
                  : (finish) {
                      finish();
                      unawaited(_saveToGallery());
                    },
              // Each opening of a tool starts it afresh, also Blur right
              // after Draw.
              child: KeyedSubtree(
                key: ValueKey((_mode, _editingText)),
                child: _modeView(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeView(BuildContext context) {
    switch (_mode) {
      case EditorMode.crop:
        return CropMode(
          session: _session,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.crop),
        );
      case EditorMode.text:
        return TextMode(
          session: _session,
          editing: _editingText,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.text),
        );
      case EditorMode.draw || EditorMode.blur:
        return BrushMode(
          kind: _mode == EditorMode.draw ? BrushKind.draw : BrushKind.blur,
          session: _session,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(_mode),
        );
      case EditorMode.enhance:
        return EnhanceMode(
          session: _session,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.enhance),
        );
      case EditorMode.filters:
        return FiltersMode(
          session: _session,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.filters),
        );
      case EditorMode.altText:
        return AltTextMode(
          session: _session,
          onDone: (text) {
            _setAlt(text);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.altText),
        );
      case EditorMode.redact:
        return RedactMode(
          session: _session,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.redact),
        );
      case EditorMode.collage:
        return CollageMode(
          session: _session,
          pickImage: _pickEmbedded,
          onImageFailed: _cantUse,
          onDone: (edit) {
            _session.apply(edit);
            _toMain();
          },
          onCancel: _cancelOf(EditorMode.collage),
        );
      case EditorMode.main:
        return _main(context);
    }
  }

  Widget _main(BuildContext context) {
    final canFinish =
        !_finishing && !_altTooLong && (_session.ready || _session.failed);
    final canEdit = !_finishing && !_picking && _session.ready;
    final warning = widget.warning;
    return EditorLayout(
      bar: (wide) => EditorTopBar(
        leading: [
          EditorRoundButton(
            icon: Icons.close,
            label: 'Cancel',
            onPressed: _finishing ? null : _close,
          ),
        ],
        title: 'Edit image',
        saveAction: wide && widget.onSaveToGallery != null
            ? _saveToGallery
            : null,
        saveEnabled: canEdit,
        actionLabel: 'Next',
        onAction: canFinish ? _next : null,
      ),
      notice: warning == null
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  warning,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.appColors.warning),
                ),
              ),
            ),
      tools: _tools(save: false),
      stage: CanvasItems(
        session: _session,
        enabled: canEdit,
        onEditText: _editText,
      ),
      panelTitle: 'This photo',
      panel: (context, wide) => wide ? _photoPanel() : _toolGrid(),
    );
  }

  /// Beside the photo: its description, and how to move what is on it.
  Widget _photoPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      EditorSection(
        wide: true,
        label: 'Alt text',
        labelSpoken: false,
        child: EditorAltField(
          label: 'Alt text',
          controller: _alt,
          onChanged: (text) {
            final fits = EditorAltField.fits(text);
            if (fits) _session.setAlt(text);
            if (fits == _altTooLong) setState(() => _altTooLong = !fits);
          },
        ),
      ),
      Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          border: Border.all(color: EditorColors.line),
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
        child: const Text.rich(
          TextSpan(
            style: TextStyle(
              color: EditorColors.hint,
              fontSize: AppFontSize.label,
              height: 20 / AppFontSize.label,
            ),
            children: [
              TextSpan(
                text: 'Moving things\n',
                style: TextStyle(
                  color: EditorColors.onButton,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text:
                    'Drag text or an added photo to move it, pinch or scroll '
                    'to resize it. Drop it on the bin to remove it. Click '
                    'text to change it.',
              ),
            ],
          ),
        ),
      ),
    ],
  );

  /// The room a tool's name needs.
  static const double _nameWidth = 58;

  /// Under the photo on a phone: how to move what is on it while there is
  /// something, and every tool.
  Widget _toolGrid() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_session.edit.layers.any((l) => l is TextLayer || l is PhotoLayer))
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.smd),
          child: EditorHint(
            'Drag text or an added photo to move it. Tap text to change it.',
            wide: false,
          ),
        ),
      LayoutBuilder(
        builder: (context, box) {
          // Six across, fewer where larger text would cut the names.
          final name = MediaQuery.textScalerOf(context).scale(_nameWidth);
          final across = (box.maxWidth / name).floor().clamp(3, 6);
          return Wrap(
            runSpacing: AppSpacing.smd,
            children: [
              for (final tool in _tools(save: true))
                SizedBox(
                  width: box.maxWidth / across - 0.01,
                  child: Center(
                    child: EditorToolButton(
                      icon: tool.icon,
                      label: tool.label,
                      onPressed: tool.onPressed,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
