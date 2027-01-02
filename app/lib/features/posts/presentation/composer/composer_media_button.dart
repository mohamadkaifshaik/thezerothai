import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/data/upload/media_repository.dart';
import '../../../media/domain/media_feature_flag.dart' show kMaxPostImages;
import '../../../media/presentation/bloc/attachments_cubit.dart';
import '../../../media/presentation/media_error_messages.dart'
    show kPickFailedMessage;
import '../../../media/presentation/widgets/media_editors.dart';
import '../../domain/composer_attachment_rules.dart';
import 'composer_cubit.dart';
import 'composer_frame.dart' show ComposerTool;
import 'composer_tool_button.dart';

/// The one way in for pictures: photos, and a video or a GIF where the post
/// can carry one. With a choice to make it asks in a menu; [onPhotos] opens
/// the phone's own panel instead, which offers the others itself.
class ComposerMediaButton extends StatelessWidget {
  const ComposerMediaButton({
    super.key,
    required this.photo,
    this.video,
    this.gif,
    this.onPhotos,
    this.selected = false,
  });

  /// Why photos, a video or a GIF are off for a rule, or none. A null [video]
  /// or [gif]: this post never takes one.
  final ComposerBlock photo;
  final ComposerBlock? video;
  final ComposerBlock? gif;

  /// Null opens the device's picker.
  final VoidCallback? onPhotos;

  /// The panel of photos is open.
  final bool selected;

  static Future<void> _takePhoto(
    BuildContext context,
    CameraPhotoService camera,
  ) async {
    final cubit = context.read<AttachmentsCubit>();
    final Uint8List? bytes;
    try {
      bytes = await camera.takePhoto();
    } on Object {
      if (context.mounted) showAppSnack(context, kPickFailedMessage);
      return;
    }
    if (bytes == null || cubit.isClosed) return;
    unawaited(cubit.addImages([bytes]));
  }

  @override
  Widget build(BuildContext context) {
    final submitting = context.select(
      (ComposerCubit c) => c.state.isSubmitting,
    );
    // Also off while media is being prepared or uploaded: a second pick would
    // race the first one's processing queue.
    final (full, busy) = context.select(
      (AttachmentsCubit c) => (c.state.isFull, c.state.isBusy),
    );
    final off = submitting || busy;
    final photoReason = photo != ComposerBlock.none
        ? photo.photoTooltip
        : full
        ? '$kMaxPostImages photos is the limit'
        : null;
    final ways = <_MediaWay>[
      _MediaWay(
        icon: DzIcons.image,
        label: 'Photos',
        reason: photoReason,
        onPick: onPhotos ?? () => context.read<AttachmentsCubit>().pick(),
      ),
      // The panel of photos has its own Camera tile.
      if (onPhotos == null)
        if (context.read<CameraPhotoService?>() case final camera?)
          _MediaWay(
            icon: DzIcons.camera,
            label: 'Camera',
            reason: photoReason,
            onPick: () => unawaited(_takePhoto(context, camera)),
          ),
      if (video case final block?) ...[
        _MediaWay(
          icon: DzIcons.video,
          label: 'Video',
          reason: block == ComposerBlock.none ? null : block.videoTooltip,
          onPick: () =>
              unawaited(pickComposerVideo(context, fromFiles: kIsWeb)),
        ),
        if (!kIsWeb)
          _MediaWay(
            icon: DzIcons.document,
            label: 'Video from files',
            reason: block == ComposerBlock.none ? null : block.videoTooltip,
            onPick: () =>
                unawaited(pickComposerVideo(context, fromFiles: true)),
          ),
      ],
      if (gif case final block?)
        _MediaWay(
          icon: DzIcons.gif,
          label: 'GIF',
          reason: block == ComposerBlock.none ? null : block.gifTooltip,
          onPick: () => context.read<AttachmentsCubit>().pickGif(),
        ),
    ];
    final open = [
      for (final way in ways)
        if (way.reason == null) way,
    ];
    return ComposerTool(
      blockedReason: open.isEmpty ? photoReason : null,
      onBlocked: (reason) => showAppSnack(context, reason),
      child: Builder(
        builder: (anchor) => ComposerToolButton(
          icon: DzIcons.image,
          tooltip: open.isEmpty
              ? photoReason!
              : video == null
              ? 'Add photos'
              : 'Add photos or video',
          selected: selected,
          onPressed: off || open.isEmpty
              ? null
              : onPhotos != null && photoReason == null
              ? onPhotos
              : ways.length == 1
              ? ways.single.onPick
              : () => unawaited(_ask(anchor, ways)),
        ),
      ),
    );
  }

  static Future<void> _ask(BuildContext anchor, List<_MediaWay> ways) async {
    final overlay =
        Navigator.of(anchor).overlay!.context.findRenderObject()! as RenderBox;
    final box = anchor.findRenderObject()! as RenderBox;
    final way = await showMenu<_MediaWay>(
      context: anchor,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final way in ways)
          PopupMenuItem(
            value: way,
            enabled: way.reason == null,
            // Off: the reason in place of the name.
            child: AppMenuItemRow(
              icon: way.icon,
              label: way.reason ?? way.label,
            ),
          ),
      ],
    );
    way?.onPick();
  }
}

class _MediaWay {
  const _MediaWay({
    required this.icon,
    required this.label,
    required this.reason,
    required this.onPick,
  });

  final DzIconData icon;
  final String label;

  /// Why it is off, or null.
  final String? reason;
  final VoidCallback onPick;
}

/// Picks one video for the post in [context]; the editor opens as soon as it
/// is picked.
Future<void> pickComposerVideo(
  BuildContext context, {
  required bool fromFiles,
}) {
  final attachments = context.read<AttachmentsCubit>();
  final repository = context.read<MediaRepository?>();
  return attachments.pickVideo(
    fromFiles: fromFiles,
    chooseProject: (path) async => context.mounted
        ? showVideoEditor(
            context,
            path,
            null,
            opening: true,
            transcribe: repository?.transcribeVideoAudio,
            onSaveCopy: (project) => attachments.saveVideoCopy(path, project),
          )
        : null,
  );
}
