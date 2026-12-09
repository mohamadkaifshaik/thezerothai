import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/layout/tablet_modal.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/image/image_picker_service.dart';
import '../../domain/photo_edit.dart';
import 'photo_editor/alt_text_mode.dart';
import 'photo_editor/editor_session.dart';
import 'photo_editor/editor_shell.dart';

/// What the editor returns on Next (or the alt text's Done).
@immutable
class PhotoEditResult {
  const PhotoEditResult({required this.edit, required this.altText});
  final PhotoEdit edit;
  final String altText;
}

/// Opens X's photo editor: a full-screen sheet on a phone, a dialog on the
/// tablet and desktop layouts (the app's sheet mapping, `showAppSheet`).
/// Returns the edit and alt text on Next, or null on ✕, Discard or dismiss.
///
/// [source] is the unedited, oriented photo (the cubit's `previewOf`, at most
/// 2048 px). A GIF, or a photo without a source, opens the Alt text screen
/// alone, showing [preview]; its Done returns [initialEdit] with the text.
Future<PhotoEditResult?> showPhotoEditor(
  BuildContext context, {
  Uint8List? source,
  Uint8List? preview,
  PhotoEdit initialEdit = PhotoEdit.none,
  String initialAlt = '',
  bool isGif = false,
  String? warning,
  Future<void> Function(PhotoEdit)? onSaveToGallery,
  ImagePickerService? picker,
}) {
  final inDialog = TabletModalHost.of(context) != null;
  return showAppSheet<PhotoEditResult>(
    context: context,
    semanticLabel: isGif ? 'Edit GIF' : 'Edit image',
    // A drag on the photo must never pull the sheet down.
    enableDrag: false,
    material: const MaterialSheetOptions(
      isScrollControlled: true,
      showDragHandle: false,
      useSafeArea: true,
      useRootNavigator: true,
    ),
    tabletDialogMaxWidth: 720,
    builder: (context) => PhotoEditorView(
      source: isGif ? null : source,
      preview: preview,
      initialEdit: initialEdit,
      initialAlt: initialAlt,
      warning: warning,
      onSaveToGallery: onSaveToGallery,
      picker: picker ?? PlatformImagePickerService(),
      expand: !inDialog,
    ),
  );
}

/// The editor's route content: owns the [EditorSession] (decoding [source])
/// and shows the [EditorShell], or only [AltTextMode] when there is no
/// [source].
class PhotoEditorView extends StatefulWidget {
  const PhotoEditorView({
    super.key,
    this.source,
    this.preview,
    this.initialEdit = PhotoEdit.none,
    this.initialAlt = '',
    this.warning,
    this.onSaveToGallery,
    required this.picker,
    this.expand = false,
  });

  final Uint8List? source;
  final Uint8List? preview;
  final PhotoEdit initialEdit;
  final String initialAlt;
  final String? warning;
  final Future<void> Function(PhotoEdit)? onSaveToGallery;
  final ImagePickerService picker;

  /// Fill the height the host gives (the phone sheet); else a fixed height
  /// (dialogs size to their content).
  final bool expand;

  @override
  State<PhotoEditorView> createState() => _PhotoEditorViewState();
}

class _PhotoEditorViewState extends State<PhotoEditorView> {
  late final EditorSession _session = EditorSession(
    initialEdit: widget.initialEdit,
    initialAlt: widget.initialAlt,
    preview: widget.preview,
  );

  /// The Alt text screen's text as typed (only when it shows alone).
  late String _draftAlt = widget.initialAlt;

  @override
  void initState() {
    super.initState();
    final source = widget.source;
    if (source != null) _session.load(source);
  }

  /// System back on the Alt text screen alone: as the editor's ✕, it closes
  /// at once when the text is unchanged and otherwise asks first.
  Future<void> _cancelAlt() async {
    if (_draftAlt == widget.initialAlt || await confirmDiscardEdits(context)) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = widget.source == null
        ? PopScope<Object?>(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _cancelAlt();
            },
            child: AltTextMode(
              session: _session,
              onChanged: (text) => _draftAlt = text,
              onDone: (text) => Navigator.of(
                context,
              ).pop(PhotoEditResult(edit: widget.initialEdit, altText: text)),
              onCancel: _cancelAlt,
            ),
          )
        : EditorShell(
            session: _session,
            warning: widget.warning,
            onSaveToGallery: widget.onSaveToGallery,
            picker: widget.picker,
          );
    final themed = Theme(
      data: buildAppTheme(brightness: Brightness.dark),
      child: Material(type: MaterialType.transparency, child: content),
    );
    final media = MediaQuery.sizeOf(context);
    return ColoredBox(
      color: AppColors.photoBackground,
      child: widget.expand
          // The sheet does not lift for the keyboard by itself. Lifted, the
          // keyboard no longer covers it: Text mode must not lift again.
          ? Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: SizedBox(height: media.height, child: themed),
              ),
            )
          : SizedBox(height: math.min(720, media.height * 0.85), child: themed),
    );
  }
}
