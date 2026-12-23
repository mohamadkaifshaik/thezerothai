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
      page = const AppLoadMoreFooter.loading();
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
            AppPillButton(
              label: 'Retry',
              variant: AppButtonVariant.text,
              onPressed: cubit.retryLoadMore,
            ),
          ],
        ),
      );
    } else if (state.hasMore) {
      // Pages can come back short; the button always makes progress.
      page = Center(
        child: AppPillButton(
          label: 'Show more replies',
          variant: AppButtonVariant.text,
          onPressed: cubit.loadMore,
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
                  padding: const EdgeInsetsDirectional.only(
                    start: kFeedPostGutter,
                    bottom: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      AppPillButton(
                        label: 'Retry',
                        variant: AppButtonVariant.text,
                        onPressed: () => sender.retry(r.localId),
                      ),
                      AppPillButton(
                        label: 'Discard',
                        variant: AppButtonVariant.text,
                        onPressed: () => sender.dismiss(r.localId),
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
