import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../domain/chat_file_format.dart';
import '../../domain/chat_files.dart';
import '../../domain/chat_images.dart';
import 'chat_image.dart' show maybeChatImages;
import 'message_bubble.dart' show messageBubbleForeground;

abstract final class FileCopy {
  static const save = 'Save file';
  static const saved = 'Saved';
  static const expired = 'No longer available';
  static const failed = "Couldn't save it. Tap to try again.";
  static const sending = 'Sending file…';
  static const saving = 'Saving file…';
}

/// Where files are saved above [context], or null when there is no such place.
ChatFileSaver? maybeFileSaver(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatFileSaver>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// Saves the received file [attachment] of [scope] where the person says, a
/// part at a time. False when they changed their mind. Throws when it cannot be
/// loaded or written; nothing half-written stays.
Future<bool> saveChatFile(
  BuildContext context,
  ChatScope scope,
  pb.MessageAttachment attachment, {
  String messageId = '',
  void Function(double done)? onProgress,
}) async {
  final saver = maybeFileSaver(context);
  final images = maybeChatImages(context);
  if (saver == null || images == null) throw StateError('nowhere to save');
  final media = attachment.media;
  final parts = sealedChatFileParts(media.sizeBytes.toInt());
  final sink = await saver.create(
    safeFileName(attachment.fileName),
    media.mimeType,
  );
  if (sink == null) return false;
  try {
    for (var i = 0; i < parts; i++) {
      onProgress?.call(i / parts);
      await sink.add(
        await images.openPart(scope, media, i, messageId: messageId),
      );
    }
    await sink.close();
  } on Object {
    await sink.abandon();
    rethrow;
  }
  return true;
}

/// A file inside a bubble: its name and size, and a button that saves it. It is
/// loaded only then, and never opened by the app.
class FileMessageView extends StatefulWidget {
  const FileMessageView({
    super.key,
    required this.scope,
    required this.attachment,
    required this.own,
    this.messageId = '',
    this.uploading = false,
    this.progress,
    this.pending = false,
  });

  final ChatScope scope;
  final pb.MessageAttachment attachment;
  final bool own;
  final String messageId;

  /// On its way up.
  final bool uploading;
  final double? progress;

  /// An own one that is not sent yet.
  final bool pending;

  static const saveKey = ValueKey('file-save');

  @override
  State<FileMessageView> createState() => _FileMessageViewState();
}

class _FileMessageViewState extends State<FileMessageView> {
  bool _saving = false;
  double? _done;
  String? _line;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _done = null;
      _line = null;
    });
    String? line;
    try {
      final saved = await saveChatFile(
        context,
        widget.scope,
        widget.attachment,
        messageId: widget.messageId,
        onProgress: (done) {
          if (mounted) setState(() => _done = done);
        },
      );
      if (saved) line = FileCopy.saved;
    } on ChatImageException catch (e) {
      line = e.message == kChatFileExpired ? FileCopy.expired : FileCopy.failed;
    } on Object {
      line = FileCopy.failed;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _line = line;
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = messageBubbleForeground(context, own: widget.own);
    final text = Theme.of(context).textTheme;
    final name = safeFileName(widget.attachment.fileName);
    final facts = fileFactsText(
      name,
      chatFileSizeOf(widget.attachment.media.sizeBytes.toInt()),
    );
    final busy = widget.uploading || _saving;
    final progress = widget.uploading ? widget.progress : _done;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DzIcon(DzIcons.document, color: color, size: 28),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: AppTypeTokens.weightLabel,
                ),
              ),
              Semantics(
                liveRegion: _line != null,
                child: Text(
                  _line == null ? facts : '$facts · $_line',
                  style: text.bodySmall?.copyWith(
                    color: color.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (busy || !widget.pending) ...[
          const SizedBox(width: AppSpacing.xs),
          SizedBox.square(
            dimension: AppSpacing.minTapTarget,
            child: busy
                ? Center(
                    child: AppSpinner(
                      size: AppIconSize.lg,
                      color: color,
                      value: (progress ?? 1) >= 1 ? null : progress,
                      semanticsLabel: widget.uploading
                          ? FileCopy.sending
                          : FileCopy.saving,
                    ),
                  )
                : AppIconButton(
                    key: FileMessageView.saveKey,
                    icon: DzIcons.download,
                    tooltip: FileCopy.save,
                    color: color,
                    onPressed: maybeFileSaver(context) == null ? null : _save,
                  ),
          ),
        ],
      ],
    );
  }
}
