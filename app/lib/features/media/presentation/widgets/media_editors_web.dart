import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../../../core/widgets/states/deferred_page.dart';
import '../../domain/photo_edit.dart';
import '../../domain/video_edit.dart';
import 'photo_edit_result.dart';
import 'photo_editor.dart' deferred as photo_editor;
import 'video_editor.dart' deferred as video_editor;

final _photo = DeferredLibrary(photo_editor.loadLibrary);
final _video = DeferredLibrary(video_editor.loadLibrary);

/// Loads both ahead of need: a picked photo opens its editor by itself.
void prepareMediaEditors() {
  _photo.prepare();
  _video.prepare();
}

Future<PhotoEditResult?> showPhotoEditor(
  BuildContext context, {
  Uint8List? source,
  Uint8List? preview,
  PhotoEdit initialEdit = PhotoEdit.none,
  String initialAlt = '',
  bool isGif = false,
  String? warning,
  Future<void> Function(PhotoEdit)? onSaveToGallery,
}) async {
  if (!await loadForUse(context, _photo) || !context.mounted) return null;
  return photo_editor.showPhotoEditor(
    context,
    source: source,
    preview: preview,
    initialEdit: initialEdit,
    initialAlt: initialAlt,
    isGif: isGif,
    warning: warning,
    onSaveToGallery: onSaveToGallery,
  );
}

Future<VideoProject?> showVideoEditor(
  BuildContext context,
  String path,
  VideoProject? initial, {
  bool opening = false,
  int savedLabels = 0,
  Future<List<VideoCaption>> Function(Uint8List, String)? transcribe,
  Future<void> Function(VideoProject)? onSaveCopy,
}) async {
  if (!await loadForUse(context, _video) || !context.mounted) return null;
  return video_editor.showVideoEditor(
    context,
    path,
    initial,
    opening: opening,
    savedLabels: savedLabels,
    transcribe: transcribe,
    onSaveCopy: onSaveCopy,
  );
}
