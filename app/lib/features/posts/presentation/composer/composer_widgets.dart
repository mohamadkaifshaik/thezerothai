part of 'composer_screen.dart';

/// The "Add photos" action in the composer's tool row. Disabled while the
/// post is sending or when the photo limit is reached.
class AddPhotoButton extends StatelessWidget {
  const AddPhotoButton({super.key, required this.block, this.onPressed});

  /// Why photos are off for a rule (a poll or a GIF), or none.
  final ComposerBlock block;

  /// Null opens the device's picker.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final submitting = context.select(
      (ComposerCubit c) => c.state.isSubmitting,
    );
    // Also off while photos are being prepared/uploaded: a second pick
    // would race the first one's processing queue.
    return BlocSelector<AttachmentsCubit, AttachmentsState, (bool, bool)>(
      selector: (state) => (state.isFull, state.isBusy),
      builder: (context, flags) {
        final (full, busy) = flags;
        return IconButton(
          tooltip: block != ComposerBlock.none
              ? block.photoTooltip
              : full
              ? '$kMaxPostImages photos is the limit'
              : 'Add photos',
          icon: const Icon(Icons.image_outlined),
          onPressed: submitting || full || busy || block != ComposerBlock.none
              ? null
              : onPressed ?? () => context.read<AttachmentsCubit>().pick(),
        );
      },
    );
  }
}

/// The plan the post shares, under the text field: the compact plan card
/// ([PostBeaconEmbed] in preview mode: no tap, no Join) with a remove button,
/// or a plain line after a page reload (the plan is still sent by id).
class _PlanPreview extends StatelessWidget {
  const _PlanPreview({required this.preview, required this.onRemove});

  final pb.BeaconPreview? preview;

  /// Null while the post is being sent.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = preview;
    return Padding(
      key: const ValueKey('composer-plan-preview'),
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: plan == null
                ? Text(
                    'Sharing a plan',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : PostBeaconEmbed(
                    beacon: plan,
                    authorIsViewer: true,
                    preview: true,
                  ),
          ),
          AppIconButton(
            icon: Icons.close,
            tooltip: 'Remove plan',
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// The quoted post under the text field: the frozen snapshot the router
/// passed, or a plain line after a page reload (the server still embeds the
/// original). It lives in the scroll area under the input, never above it.
class _QuotePreview extends StatelessWidget {
  const _QuotePreview({required this.preview});

  final pb.EmbeddedPost? preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quoted = preview;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: quoted == null
          ? Text(
              'Quoting a post',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : EmbeddedPostCard(embedded: quoted, maxTextLines: 4),
    );
  }
}

class _AddVideoButton extends StatelessWidget {
  const _AddVideoButton({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final attachments = context.read<AttachmentsCubit>();
    final repository = context.read<MediaRepository?>();
    // X opens the editor as soon as one video is picked.
    Future<void> pick(bool fromFiles) => attachments.pickVideo(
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
    const icon = Icon(Icons.video_library_outlined);
    if (kIsWeb) {
      return IconButton(
        tooltip: 'Add video',
        icon: icon,
        onPressed: enabled ? () => pick(true) : null,
      );
    }
    return PopupMenuButton<bool>(
      tooltip: 'Add video',
      icon: icon,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(ComposerFrame.toolSize),
        minimumSize: const Size.square(ComposerFrame.toolSize),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: context.appColors.accentText,
      ),
      enabled: enabled,
      onSelected: pick,
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: false,
          child: AppMenuItemRow(
            icon: Icons.photo_library_outlined,
            label: 'Photo library',
          ),
        ),
        PopupMenuItem(
          value: true,
          child: AppMenuItemRow(
            icon: Icons.folder_open_outlined,
            label: 'Browse files',
          ),
        ),
      ],
    );
  }
}
