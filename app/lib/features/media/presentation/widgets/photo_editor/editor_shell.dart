import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/overlays/app_dialog.dart';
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
import 'enhance_mode.dart';
import 'filters_mode.dart';
import 'more_sheet.dart';
import 'redact_mode.dart';
import 'text_mode.dart';

/// X's `Discard edits?` prompt: true for `Discard`, false for
/// `Keep editing` or a dismiss.
Future<bool> confirmDiscardEdits(BuildContext context) async {
  final discard = await showAppMaterialDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Discard edits?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep editing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard ?? false;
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

/// X's editor around [session]: the main screen (✕, `Edit image`, Next, the
/// photo and the tool row) and the tool modes over it.
///
/// Each mode widget takes a required `session`, `onDone` (the new
/// [PhotoEdit]) and `onCancel`; its Done goes through [EditorSession.apply] back to the main screen. Only Crop
/// and Collage show a ✕; in every mode system back cancels the mode. On the
/// main screen the ✕ and system back close at once when nothing changed, and
/// otherwise ask `Discard edits?`.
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

  /// Saves a copy (the More sheet's `Save to gallery`).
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

  /// The More sheet is open.
  bool _moreOpen = false;

  /// A pick for Add photo or Collage is running; another is ignored. On the
  /// main screen the tools are off meanwhile, so Add photo's result always
  /// lands there.
  bool _picking = false;

  /// The text Text mode edits (its index in the layers); null adds one.
  int? _editingText;

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  static final _log = Logger('media.photo_editor');

  EditorSession get _session => widget.session;

  void _toMain() => setState(() {
    _mode = EditorMode.main;
    _editingText = null;
  });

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

  Future<void> _close() async {
    if (_finishing) return;
    if (!_session.changed) {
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
      _messenger.currentState?.showSnackBar(
        const SnackBar(content: Text("Couldn't apply the edits. Try again.")),
      );
    }
  }

  Future<void> _more(BuildContext context) async {
    // Two quick taps on More open one sheet.
    if (_moreOpen) return;
    _moreOpen = true;
    final MoreAction? action;
    try {
      action = await showMoreSheet(
        context,
        canSaveToGallery: widget.onSaveToGallery != null,
      );
    } finally {
      _moreOpen = false;
    }
    if (!mounted || _mode != EditorMode.main || _finishing) return;
    switch (action) {
      case MoreAction.redact:
        _open(EditorMode.redact);
      case MoreAction.enhance:
        _open(EditorMode.enhance);
      case MoreAction.filters:
        _open(EditorMode.filters);
      case MoreAction.altText:
        _open(EditorMode.altText);
      case MoreAction.addPhoto:
        await _addPhoto();
      case MoreAction.collage:
        _open(EditorMode.collage);
      case MoreAction.saveToGallery:
        await _saveToGallery();
      case null:
        break;
    }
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
    _messenger.currentState?.showSnackBar(
      const SnackBar(content: Text("Can't use that photo.")),
    );
  }

  /// X's Add photo: the picked image, 0.4 of the photo's shorter side, in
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
    _messenger.currentState?.showSnackBar(SnackBar(content: Text(message)));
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
            builder: (context, _) => _modeView(context),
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
            _session.setAlt(text);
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
    final canFinish = !_finishing && (_session.ready || _session.failed);
    final canEdit = !_finishing && !_picking && _session.ready;
    final warning = widget.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorTopBar(
          leading: [
            EditorRoundButton(
              icon: Icons.close,
              label: 'Cancel',
              onPressed: _finishing ? null : _close,
            ),
          ],
          title: 'Edit image',
          actionLabel: 'Next',
          onAction: canFinish ? _next : null,
        ),
        if (warning != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CanvasItems(
              session: _session,
              enabled: canEdit,
              onEditText: _editText,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Row(
            children: [
              for (final (icon, label, mode) in const [
                (Icons.crop, 'Crop', EditorMode.crop),
                (Icons.text_fields, 'Text', EditorMode.text),
                (Icons.draw_outlined, 'Draw', EditorMode.draw),
                (Icons.blur_on, 'Blur', EditorMode.blur),
              ])
                Expanded(
                  child: Center(
                    child: EditorToolButton(
                      icon: icon,
                      label: label,
                      onPressed: canEdit ? () => _open(mode) : null,
                    ),
                  ),
                ),
              Expanded(
                child: Center(
                  child: EditorToolButton(
                    icon: Icons.more_horiz,
                    label: 'More',
                    onPressed: canEdit ? () => _more(context) : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
