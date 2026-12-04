part of 'thread_screen.dart';

/// Below the replies: the viewer's reply in flight, then the page state
/// (spinner / inline retry / "Show more replies" / empty guidance).
class _Footer extends StatelessWidget {
  const _Footer({
    required this.state,
    required this.empty,
    this.showComposerPending = true,
    this.emptySubtitle = 'Start the conversation below.',
  });

  final ThreadState state;
  final bool empty;

  /// Show the docked composer's reply in flight (needs a [ComposerCubit]
  /// above). A page with no composer of its own turns it off.
  final bool showComposerPending;
  final String emptySubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ThreadCubit>();
    final Widget page;
    if (state.loadingMore) {
      page = const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    } else if (state.loadMoreError != null) {
      page = Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                "Couldn't load more replies.",
                style: theme.textTheme.bodyMedium,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSpacing.minTapTarget),
              ),
              onPressed: cubit.retryLoadMore,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    } else if (state.hasMore) {
      // Pages can come back short; the button always makes progress.
      page = Center(
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, AppSpacing.minTapTarget),
          ),
          onPressed: cubit.loadMore,
          child: const Text('Show more replies'),
        ),
      );
    } else if (empty) {
      page = AppEmptyView(
        icon: Icons.chat_bubble_outline,
        title: 'No replies yet',
        subtitle: emptySubtitle,
      );
    } else {
      page = const SizedBox.shrink();
    }
    return Column(
      children: [
        if (showComposerPending)
          BlocBuilder<ComposerCubit, ComposerState>(
            buildWhen: (a, b) => a.isSubmitting != b.isSubmitting,
            builder: (context, composer) => composer.isSubmitting
                ? Column(
                    children: [
                      PendingPostRow(
                        text: composer.draft.text,
                        author: viewerAuthorSnapshot(
                          context.read<OnboardingBloc>().state.profile,
                        ),
                        // The spinner on the button is the one live
                        // announcement ("Sending reply").
                        semanticsLabel: null,
                      ),
                      const Divider(height: 1),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        _BackgroundReplies(state: state),
        page,
      ],
    );
  }
}

/// The viewer's replies with media that are uploading or failed (the reply
/// page closed at once and the [ReplySender] carries them), to a post this
/// thread shows. Each goes once it is sent: the thread takes the reply in.
class _BackgroundReplies extends StatelessWidget {
  const _BackgroundReplies({required this.state});

  final ThreadState state;

  static ReplySender? _senderOf(BuildContext context) {
    try {
      return context.read<ReplySender>();
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sender = _senderOf(context);
    if (sender == null) return const SizedBox.shrink();
    return ValueListenableBuilder<List<PendingReply>>(
      valueListenable: sender.replies,
      builder: (context, replies, _) {
        final here = [
          for (final r in replies)
            if (r.status != PendingReplyStatus.sent &&
                threadShowsPost(state, r.replyToPostId))
              r,
        ];
        if (here.isEmpty) return const SizedBox.shrink();
        final author = viewerAuthorSnapshot(
          context.read<OnboardingBloc>().state.profile,
        );
        final theme = Theme.of(context);
        return Column(
          children: [
            for (final r in here) ...[
              PendingPostRow(
                key: ValueKey('background-reply-${r.localId}'),
                text: r.text,
                author: author,
                thumbnails: r.thumbnails,
                semanticsLabel: r.status == PendingReplyStatus.failed
                    ? 'Reply not sent'
                    : 'Sending your reply',
                statusText: switch (r.status) {
                  PendingReplyStatus.failed => r.error ?? 'Not sent.',
                  _ when r.uploading =>
                    r.video
                        ? 'Uploading video...'
                        : r.photosTotal == 1
                        ? 'Uploading photo...'
                        : 'Uploading ${r.photosDone + 1} of '
                              '${r.photosTotal}...',
                  _ => 'Replying...',
                },
              ),
              if (r.status == PendingReplyStatus.failed)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: postCardGutterOf(context) + kPostAvatarInset,
                    bottom: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => sender.retry(r.localId),
                        child: const Text('Retry'),
                      ),
                      TextButton(
                        onPressed: () => sender.dismiss(r.localId),
                        style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.onSurfaceVariant,
                        ),
                        child: const Text('Discard'),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 1),
            ],
          ],
        );
      },
    );
  }
}

/// Whether [state] shows the post [postId] (the open post, its context, the
/// author's chain or a loaded reply): a reply to it belongs to this thread.
bool threadShowsPost(ThreadState state, String postId) {
  if (postId.isEmpty) return false;
  bool same(pb.PostView? v) => v != null && v.post.postId == postId;
  return same(state.focal) ||
      same(state.parent) ||
      same(state.root) ||
      state.authorThread.any(same) ||
      state.replies.any(same) ||
      state.subReplies.values.any((list) => list.any(same));
}

/// Docked below the thread on phones and inline on wider screens.
class _ReplyComposer extends StatefulWidget {
  const _ReplyComposer({
    required this.focusNode,
    this.blocked = false,
    this.blockedHint = kReplyNotAllowedHint,
    this.compact = false,
  });

  /// The viewer may not reply to the open post: the field and Reply are
  /// disabled, with [blockedHint] ("Only members of `<name>` can reply" for a
  /// post in a community, else a why-less one).
  final bool blocked;
  final String blockedHint;

  /// Focused by Reply on the open post.
  final FocusNode focusNode;

  /// The phone row (below 600 dp): a 36 dp avatar, the 15 sp prompt and the
  /// compact Reply, at the design's 12 / 20 padding. Wider keeps the 48 dp
  /// avatar column and the 20 sp prompt.
  final bool compact;

  @override
  State<_ReplyComposer> createState() => _ReplyComposerState();
}

class _ReplyComposerState extends State<_ReplyComposer> {
  // Starts from the cubit's text: the composer is rebuilt when the window
  // crosses the inline / docked width, and the draft must survive it.
  late final _controller = TextEditingController(
    text: context.read<ComposerCubit>().state.draft.text,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ComposerCubit>();
    return BlocConsumer<ComposerCubit, ComposerState>(
      listenWhen: (before, after) =>
          (after.status == ComposerStatus.posted &&
              before.status != ComposerStatus.posted) ||
          (after.sessionEnded && !before.sessionEnded),
      // The thread screen clears the cubit's draft on a post, the cubit itself
      // when the session ended (the old account's text goes); this clears the
      // field.
      listener: (context, state) => _controller.clear(),
      builder: (context, state) {
        final compact = widget.compact;
        final viewer = viewerAuthorSnapshot(
          context.read<OnboardingBloc>().state.profile,
        );
        final avatarUrl = viewer.avatarUrl;
        // Phones: the design's 15 sp / 500 prompt. Wider: X's inline prompt,
        // the 20 dp title size at regular weight.
        final textStyle = compact
            ? AppTextStyles.dzBody(theme)
            : theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w400);
        final border = OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: AppPostDetail.controlBorder(context)),
        );
        final light = theme.brightness == Brightness.light;
        final field = TextField(
          controller: _controller,
          focusNode: widget.focusNode,
          // Opened in a session that has ended: nothing more can be sent.
          enabled:
              !state.isSubmitting && !widget.blocked && !state.sessionEnded,
          minLines: 1,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [
            LengthLimitingTextInputFormatter(kComposerInputCap),
          ],
          style: textStyle,
          decoration: InputDecoration(
            hintText: widget.blocked ? widget.blockedHint : 'Post your reply',
            hintStyle: textStyle?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            filled: compact,
            fillColor: compact && light
                ? AppPalette.white
                : theme.colorScheme.surface,
            constraints: compact ? const BoxConstraints(minHeight: 44) : null,
            isDense: compact,
            contentPadding: compact
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 11)
                : null,
            border: compact ? border : InputBorder.none,
            enabledBorder: compact ? border : InputBorder.none,
            focusedBorder: compact
                ? border.copyWith(
                    borderSide: BorderSide(color: theme.colorScheme.primary),
                  )
                : InputBorder.none,
            disabledBorder: compact ? border : InputBorder.none,
          ),
          onChanged: cubit.textChanged,
        );
        if (compact) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(
                      child: AppAvatar(
                        url: avatarUrl,
                        radius: 18,
                        name: viewer.displayName,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: field),
                    const SizedBox(width: 8),
                    CharacterCounter.ring(
                      remaining: state.draft.remaining,
                      ringOf: state.draft.maxCodePoints,
                      ringSize: 20,
                      showNumber: false,
                    ),
                    const SizedBox(width: 8),
                    AppPillButton(
                      label: 'Reply',
                      compact: true,
                      size: AppButtonSize.replyDock,
                      variant: AppButtonVariant.navy,
                      busy: state.isSubmitting,
                      busySemanticsLabel: 'Sending reply',
                      onPressed: state.canSubmit && !widget.blocked
                          ? cubit.submit
                          : null,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 46),
                  child: Row(
                    children: [
                      DraftProblemHint(
                        problem: state.draft.problem,
                        limit: state.draft.maxCodePoints,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final gutter = postCardGutterOf(context);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: gutter,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: kPostAvatarGap,
                      ),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          width: AppSpacing.minTapTarget,
                          child: Center(
                            child: AppAvatar.sized(
                              url: avatarUrl,
                              size: AppAvatarSize.post,
                              name: viewer.displayName,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: field),
                    const SizedBox(width: AppSpacing.sm),
                    // The designs' `.btn.primary.sm`: a 36 dp pill in the
                    // 48 dp target.
                    AppPillButton(
                      label: 'Reply',
                      compact: true,
                      busy: state.isSubmitting,
                      busySemanticsLabel: 'Sending reply',
                      onPressed: state.canSubmit && !widget.blocked
                          ? cubit.submit
                          : null,
                    ),
                  ],
                ),
                if (state.draft.text.isNotEmpty)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      DraftProblemHint(
                        problem: state.draft.problem,
                        limit: state.draft.maxCodePoints,
                      ),
                      CharacterCounter(remaining: state.draft.remaining),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
