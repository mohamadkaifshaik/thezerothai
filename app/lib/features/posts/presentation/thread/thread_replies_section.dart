part of 'thread_screen.dart';

/// The replies of the post a [ThreadCubit] above has loaded, as one sliver,
/// for a page that shows the post itself (the article reader): "Replies · N"
/// with Top / Newest, the "Post your reply" prompt (it opens the reply page),
/// the reply rows as on the post page (nested, folded, "Show more"), then the
/// page state: more replies, the viewer's replies still sending, or "No
/// replies yet". The post author's own replies that continue it (the author
/// thread, which the server keeps out of the reply pages) come first, in
/// order.
///
/// The post itself is not drawn. Nothing while it loads but a spinner,
/// nothing when it is missing or replies are off, and a small Retry when the
/// first load fails. Paging on scroll is the page's: it calls
/// [ThreadCubit.loadMore] near its end.
class PostRepliesSliver extends StatefulWidget {
  const PostRepliesSliver({super.key});

  @override
  State<PostRepliesSliver> createState() => _PostRepliesSliverState();
}

class _PostRepliesSliverState extends State<PostRepliesSliver> {
  /// Top-level replies whose folded nested replies are expanded.
  final _expanded = <String>{};

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ThreadCubit>();
    final graphEnabled = isFeatureEnabled(context, kFeatureGraph);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    final engagementEnabled = isFeatureEnabled(context, kFeatureEngagement);
    final viewerUserId = context.read<OnboardingBloc>().state.myUserId;
    return BlocBuilder<ThreadCubit, ThreadState>(
      builder: (context, state) {
        final focal = state.focal;
        switch (state.status) {
          case ThreadStatus.loading:
            return const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            );
          case ThreadStatus.error:
            return SliverToBoxAdapter(
              child: _RepliesRetry(onRetry: () => unawaited(cubit.load())),
            );
          case ThreadStatus.notFound ||
              ThreadStatus.disabled ||
              ThreadStatus.deleted:
            return const SliverToBoxAdapter(child: SizedBox.shrink());
          case ThreadStatus.ready:
            if (focal == null) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
        }
        final tail = state.selfThreadTail;
        final replies = _orderedReplies(
          context,
          state,
          exclude: {for (final v in tail) v.post.postId},
        );
        final sortByTop = state.sort == pb.ReplySort.REPLY_SORT_TOP;
        Future<void> replyTo(pb.PostView view) async {
          final created = await context.push<pb.PostView>(
            AppRouter.composeReplyPath(view.post.postId),
          );
          if (created != null && !cubit.isClosed) cubit.replyPosted(created);
        }

        void onRelationship(graph.Relationship r) =>
            cubit.setAuthorHidden(r.userId, hidden: r.blocking || r.muting);
        final rootAuthorId = (state.root ?? focal).post.author.userId;
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RepliesHeading(
                    count: tail.length + replies.length,
                    more: state.hasMore,
                    top: sortByTop,
                    showSort: replies.isNotEmpty || state.hasMore,
                    onToggle: () => unawaited(
                      cubit.changeSort(
                        sortByTop
                            ? pb.ReplySort.REPLY_SORT_NEWEST
                            : pb.ReplySort.REPLY_SORT_TOP,
                      ),
                    ),
                  ),
                  if (!state.repliesDisabled) ...[
                    _ReplyPrompt(
                      blockedHint: replyKnownNotAllowed(focal)
                          ? replyNotAllowedHint(focal)
                          : null,
                      onTap: () => unawaited(replyTo(focal)),
                    ),
                    Divider(height: 1, color: AppPostDetail.rule(context)),
                  ],
                ],
              ),
            ),
            _nestedReplies(
              entries: [
                for (final part in tail) _ReplyLine(view: part, nested: false),
                ..._threadReplyEntries(
                  replies: replies,
                  chain: _threadChain([
                    ?state.root,
                    ?state.parent,
                    focal,
                    ...tail,
                  ]),
                  mine: state.sentReplyIds,
                  expanded: _expanded,
                  subReplies: {
                    for (final r in replies)
                      if (state.visibleSubRepliesFor(r.post.postId).isNotEmpty)
                        r.post.postId: state.visibleSubRepliesFor(
                          r.post.postId,
                        ),
                  },
                  subRepliesNextTokens: state.subRepliesNextTokens,
                  loadingSubReplies: state.loadingSubReplies,
                  // A reply to one of the author's follow-ups says which.
                  showContextChip: tail.isNotEmpty,
                ),
              ],
              sent: state.sentReplyIds,
              onMore: (entry) {
                setState(() => _expanded.add(entry.topId));
                if (entry.loadFromServer) {
                  unawaited(cubit.loadSubReplies(entry.topId));
                }
              },
              rootAuthorId: rootAuthorId,
              viewerUserId: viewerUserId,
              graphEnabled: graphEnabled,
              reportsEnabled: reportsEnabled,
              engagementEnabled: engagementEnabled,
              moderation: null,
              onDelete: cubit.deletePost,
              onRelationship: onRelationship,
              onReply: replyTo,
            ),
            SliverToBoxAdapter(
              child: _Footer(
                state: state,
                empty: tail.isEmpty && replies.isEmpty,
                showComposerPending: false,
                emptySubtitle: 'Be the first to reply.',
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The viewer's avatar and a "Post your reply" field that opens the reply
/// page (photo, GIF, the post above). With [blockedHint] the viewer may not
/// reply: the hint shows instead and nothing opens.
class _ReplyPrompt extends StatelessWidget {
  const _ReplyPrompt({required this.blockedHint, required this.onTap});

  final String? blockedHint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final viewer = viewerAuthorSnapshot(
      context.read<OnboardingBloc>().state.profile,
    );
    final blocked = blockedHint != null;
    final style = AppTextStyles.dzBody(theme)
        .copyWith(color: theme.colorScheme.onSurfaceVariant);
    final radius = BorderRadius.circular(AppRadius.panel);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AppAvatar(
              url: viewer.avatarUrl,
              radius: 18,
              name: viewer.displayName,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              button: !blocked,
              enabled: !blocked,
              child: Material(
                color: light ? AppPalette.white : theme.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(color: AppPostDetail.controlBorder(context)),
                ),
                child: InkWell(
                  key: const ValueKey('reply-prompt'),
                  borderRadius: radius,
                  onTap: blocked ? null : onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          blockedHint ?? 'Post your reply',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The first load of the replies failed: one line and Retry.
class _RepliesRetry extends StatelessWidget {
  const _RepliesRetry({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              "Couldn't load replies.",
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.minTapTarget),
            ),
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
