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
    this.postId,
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

  /// The open post: the phone bar's Photo, Emoji and Expand open the reply
  /// page for it.
  final String? postId;

  /// Phones (below 600 dp): the photo viewer's "Post your reply" bar in the
  /// app's theme. A rounded box at least [AppPhotoPanel.replyBarHeight] tall
  /// with a hairline outline, holding the viewer's 32 dp avatar and the field
  /// (typed in place), then Photo (with `media`), Emoji and Expand, which
  /// open the reply page with their picker ([ReplyStart]). Once there is
  /// text they give way to the length ring and Reply. Wider keeps the 48 dp
  /// avatar column, the 20 sp prompt and Reply.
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
            isDense: compact,
            // Phones: the bar is the box (no field fill of its own), and the
            // hint keeps to one line as the viewer's does: wrapped beside
            // the three buttons it made the empty bar taller than 55 dp.
            filled: compact ? false : null,
            floatingLabelBehavior: compact ? FloatingLabelBehavior.never : null,
            hintMaxLines: compact ? 1 : null,
            contentPadding: compact
                ? const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.smd,
                  )
                : null,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
          ),
          onChanged: cubit.textChanged,
        );
        if (compact) {
          final typing = state.draft.text.isNotEmpty || state.isSubmitting;
          final postId = widget.postId;
          final canOpen =
              postId != null && !widget.blocked && !state.sessionEnded;
          final posts = context.read<PostsRepository>();
          final photo = ReplyPickers(
            mediaFlag: isFeatureEnabled(context, kFeatureMedia),
            gifFlag: isFeatureEnabled(context, kFeatureGif),
            mediaSub: posts.subFeatureEnabled(kPostsSubFeatureMedia),
            gifSub: posts.subFeatureEnabled(kFeatureGif),
          ).photo;
          Widget open(IconData data, String label, ReplyStart start) =>
              IconButton(
                tooltip: label,
                icon: Icon(data, color: theme.colorScheme.primary),
                onPressed: () => context.push(
                  AppRouter.composeReplyPath(postId!, start: start),
                ),
              );
          return Padding(
            padding: const EdgeInsets.all(AppPhotoPanel.replyBarMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  key: const ValueKey('thread-reply-bar'),
                  decoration: BoxDecoration(
                    color: AppPostDetail.replyBarFill(context),
                    // One device pixel, as the viewer's.
                    border: Border.all(
                      color: AppPostDetail.controlBorder(context),
                      width: 0,
                    ),
                    // Round at one line; a taller draft keeps the corners.
                    borderRadius: BorderRadius.circular(
                      AppPhotoPanel.replyBarHeight / 2,
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppPhotoPanel.replyBarHeight,
                    ),
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: AppSpacing.sm,
                        end: typing ? AppSpacing.sm : 0,
                      ),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: AppAvatar(
                              url: avatarUrl,
                              radius: AppPhotoPanel.replyAvatar / 2,
                              name: viewer.displayName,
                            ),
                          ),
                          Expanded(child: field),
                          if (typing) ...[
                            CharacterCounter.ring(
                              remaining: state.draft.remaining,
                              ringOf: state.draft.maxCodePoints,
                              ringSize: 20,
                              showNumber: false,
                            ),
                            const SizedBox(width: AppSpacing.sm),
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
                          ] else if (canOpen) ...[
                            if (photo)
                              open(
                                Icons.image_outlined,
                                'Add photo',
                                ReplyStart.photo,
                              ),
                            open(
                              Icons.emoji_emotions_outlined,
                              'Add emoji',
                              ReplyStart.emoji,
                            ),
                            open(
                              Icons.open_in_full,
                              'Expand reply',
                              ReplyStart.text,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.sm + AppPhotoPanel.replyAvatar,
                  ),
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
