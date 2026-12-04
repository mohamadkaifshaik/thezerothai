part of 'composer_screen.dart';

class _ComposerTrendingTags extends StatelessWidget {
  const _ComposerTrendingTags({required this.onTag});

  final ValueChanged<String>? onTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return TrendsLoader(
      child: Builder(
        builder: (context) {
          final tags = context.watch<TrendsCubit>().state.trends.take(3);
          if (tags.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TRENDING TAGS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: light
                        ? AppPostDetail.mutedLight
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final trend in tags)
                      TextButton(
                        onPressed: onTag == null
                            ? null
                            : () => onTag!('#${trend.tag}'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          backgroundColor: light
                              ? AppPalette.composerDraftHover
                              : theme.colorScheme.secondaryContainer,
                          foregroundColor: light
                              ? AppPostDetail.authorInkLight
                              : theme.colorScheme.onSecondaryContainer,
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('#${trend.tag}'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Close at the start; Drafts (when kept) and, full screen, the Post pill at
/// the end. The dialogs carry Post in the footer and announce the title.
class _ComposerHeader extends StatelessWidget {
  const _ComposerHeader({
    required this.title,
    required this.mobilePost,
    required this.onClose,
    required this.onDrafts,
    required this.post,
  });

  final String title;
  final bool mobilePost;
  final VoidCallback? onClose;
  final VoidCallback? onDrafts;
  final Widget? post;

  @override
  Widget build(BuildContext context) =>
      mobilePost ? _mobileHeader(context) : _standardHeader(context);

  Widget _standardHeader(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(
      AppSpacing.sm,
      0,
      AppSpacing.md,
      0,
    ),
    // Grows with the pill at large text instead of clipping it.
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSize.headerRow),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
          if (post == null)
            Semantics(
              header: true,
              label: title,
              child: const SizedBox.shrink(),
            )
          else
            Expanded(
              child: Semantics(
                header: true,
                label: title,
                excludeSemantics: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.dzComposeTitle(Theme.of(context)),
                ),
              ),
            ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onDrafts != null)
                    Flexible(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size.square(
                            AppSpacing.minTapTarget,
                          ),
                        ),
                        onPressed: onDrafts,
                        child: const Text(
                          'Drafts',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  if (post case final post?) Flexible(child: post),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _mobileHeader(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPostDetail.inkLight : theme.colorScheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppPostDetail.rule(context))),
      ),
      child: ConstrainedBox(
        // The artboard's 56px content box renders at 73px with its
        // vertical padding and bottom rule.
        constraints: const BoxConstraints(minHeight: 73),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 9),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const DzIcon(DzIcons.close, size: 22),
                style: IconButton.styleFrom(
                  foregroundColor: ink,
                  minimumSize: const Size.square(44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.dzComposeTitle(theme)
                        .copyWith(color: ink),
                  ),
                ),
              ),
              if (onDrafts != null) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        foregroundColor: light
                            ? AppPalette.tealText
                            : context.appColors.accentText,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: onDrafts,
                      child: const Text(
                        'Drafts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              if (post case final post?)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.6,
                  ),
                  child: post,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Add photos" action in the composer's bottom bar. Disabled while the
/// post is sending or when the photo limit is reached.
class AddPhotoButton extends StatelessWidget {
  const AddPhotoButton({super.key, required this.block, this.outlineIcon});

  /// Why photos are off for a rule (a poll or a GIF), or none.
  final ComposerBlock block;
  final Widget? outlineIcon;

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
          icon: outlineIcon ?? const Icon(Icons.image_outlined),
          onPressed: submitting || full || busy || block != ComposerBlock.none
              ? null
              : () => context.read<AttachmentsCubit>().pick(),
        );
      },
    );
  }
}

/// "Everyone can reply" under the text: the current audience in
/// the accent colour with its icon, opening the "Who can reply?" sheet. A
/// 48dp-high target; the label follows the choice.
class _ReplyAudienceLink extends StatelessWidget {
  const _ReplyAudienceLink({
    required this.audience,
    required this.enabled,
    required this.onChanged,
  });

  final ReplyAudience audience;
  final bool enabled;
  final ValueChanged<ReplyAudience> onChanged;

  /// [anchor] is the link's own context (the tablet menu hangs from it).
  Future<void> _open(BuildContext anchor) async {
    final picked = await showReplyAudienceSheet(
      anchor,
      selected: audience,
      anchor: anchor,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = enabled
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Builder(
        builder: (link) => Semantics(
          button: true,
          enabled: enabled,
          label: audience.linkLabel,
          hint: 'Choose who can reply',
          excludeSemantics: true,
          onTap: enabled ? () => _open(link) : null,
          child: InkWell(
            onTap: enabled ? () => _open(link) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSpacing.xxl),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      replyAudienceIcon(audience),
                      size: AppIconSize.sm,
                      color: color,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        audience.linkLabel,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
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
          IconButton(
            tooltip: 'Remove plan',
            icon: const Icon(Icons.close),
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
  const _QuotePreview({required this.preview, this.inTextColumn = false});

  final pb.EmbeddedPost? preview;

  /// The phone page: inside the text column (already inset), in its colours.
  final bool inTextColumn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final quoted = preview;
    return Padding(
      padding: inTextColumn
          ? const EdgeInsets.only(top: AppSpacing.sm)
          : const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
      child: quoted == null
          ? Text(
              'Quoting a post',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: inTextColumn && light
                    ? AppPostDetail.mutedLight
                    : theme.colorScheme.onSurfaceVariant,
              ),
            )
          : EmbeddedPostCard(embedded: quoted, maxTextLines: 4),
    );
  }
}

class _AddVideoButton extends StatelessWidget {
  const _AddVideoButton({required this.enabled, this.mobileColor});

  final bool enabled;
  final Color? mobileColor;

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
    final color = mobileColor;
    final icon = color == null
        ? const Icon(Icons.video_library_outlined)
        : DzIcon(
            DzIcons.video,
            size: 22,
            color: enabled ? color : Theme.of(context).disabledColor,
          );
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
      style: color == null
          ? null
          : IconButton.styleFrom(
              fixedSize: const Size.square(_mobileToolSize),
              minimumSize: const Size.square(_mobileToolSize),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
      enabled: enabled,
      onSelected: pick,
      itemBuilder: (_) => const [
        PopupMenuItem(value: false, child: Text('Photo library')),
        PopupMenuItem(value: true, child: Text('Browse files')),
      ],
    );
  }
}
