part of 'thread_screen.dart';

class _ThreadBody extends StatefulWidget {
  const _ThreadBody({required this.showMedia, this.belowPost});

  /// The opened post shows its photos and videos.
  final bool showMedia;
  final Widget? belowPost;

  @override
  State<_ThreadBody> createState() => _ThreadBodyState();
}

class _ThreadBodyState extends State<_ThreadBody> {
  // Reply on the open post focuses the composer (X's post page).
  final _replyFocus = FocusNode(debugLabel: 'thread reply');

  @override
  void dispose() {
    _replyFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canReply = context.select(
      (ThreadCubit c) => !c.state.repliesDisabled,
    );
    // Advisory: only an explicit NOT_ALLOWED disables it.
    final replyBlocked = context.select((ThreadCubit c) {
      final focal = c.state.focal;
      return focal != null && replyKnownNotAllowed(focal);
    });
    // A post in a community: only its members may reply, and the hint says so.
    final blockedHint = context.select((ThreadCubit c) {
      final focal = c.state.focal;
      return focal == null ? kReplyNotAllowedHint : replyNotAllowedHint(focal);
    });
    final focalId = context.select(
      (ThreadCubit c) => c.state.focal?.post.postId,
    );
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final box = _ReplyBox(
      focusNode: _replyFocus,
      postId: focalId,
      blocked: replyBlocked,
      blockedHint: blockedHint,
      floating: compact,
    );
    final list = _ThreadList(
      showMedia: widget.showMedia,
      belowPost: widget.belowPost,
      onReply: canReply ? _replyFocus.requestFocus : null,
      // Phones open the reply page (with photo, GIF and the post above); the
      // floating box stays for a quick text reply. Wider windows focus the
      // box right under the post.
      replyOpensComposer: compact,
      inlineComposer: canReply && !compact ? box : null,
    );
    if (!compact || !canReply) return list;
    // The scaffold reports the box's height as the page's bottom padding, so
    // the end of the list scrolls clear of it whatever its height.
    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: list,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(AppSpacing.smd),
        child: box,
      ),
    );
  }
}

class _ThreadList extends StatefulWidget {
  const _ThreadList({
    required this.showMedia,
    this.belowPost,
    this.onReply,
    this.replyOpensComposer = false,
    this.inlineComposer,
  });

  final bool showMedia;
  final Widget? belowPost;

  /// Reply on the open post; null leaves the default (opens the post).
  final VoidCallback? onReply;

  /// Reply on the open post opens the reply composer page instead of calling
  /// [onReply] (which still says whether replying is offered at all).
  final bool replyOpensComposer;

  /// The reply composer placed right under the open post (wide screens).
  final Widget? inlineComposer;

  @override
  State<_ThreadList> createState() => _ThreadListState();
}

class _ThreadListState extends State<_ThreadList> {
  /// Top-level replies whose folded nested replies are expanded.
  final _expanded = <String>{};

  final _repliesHeading = GlobalKey(debugLabel: 'replies heading');

  /// The replies count of the open post scrolls to them.
  void _showReplies() {
    final heading = _repliesHeading.currentContext;
    if (heading == null) return;
    unawaited(
      Scrollable.ensureVisible(
        heading,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.expoOutShort,
        curve: AppMotion.expoOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ThreadCubit>();
    final graphEnabled = isFeatureEnabled(context, kFeatureGraph);
    final reportsEnabled = isFeatureEnabled(context, kFeatureReports);
    final engagementEnabled = isFeatureEnabled(context, kFeatureEngagement);
    final communitiesEnabled = isFeatureEnabled(context, kFeatureCommunities);
    final moderation = context.read<ThreadModerationCubit>();
    final moderationState = context.watch<ThreadModerationCubit>().state;
    final viewerUserId = context.read<OnboardingBloc>().state.myUserId;
    return BlocBuilder<ThreadCubit, ThreadState>(
      builder: (context, state) {
        final focal = state.focal;
        if (focal == null) return const SizedBox.shrink();
        // "Remove from Community" on replies: the root carries the
        // label, the role is the server's `viewer_role`; null = no row.
        final community = state.rootCommunity;
        final PostModerationControl? replyModeration =
            communitiesEnabled &&
                community != null &&
                moderationState.canModerate &&
                moderationState.communityId == community.id
            ? PostModerationControl(
                communityId: community.id,
                communityName: community.name,
                repliesOnly: true,
                onHide: (replyId, reason) async {
                  cubit.hideReplyLocally(replyId);
                  final error = await moderation.hide(replyId, reason);
                  if (error != null) {
                    cubit.showReplyAgain(replyId);
                    throw error;
                  }
                },
                onRestore: (replyId) async {
                  final error = await moderation.restore(replyId);
                  if (error != null) throw error;
                  cubit.showReplyAgain(replyId);
                },
              )
            : null;
        // A self-thread: the author's posts that lead to the open post stand
        // above it and the ones that continue it below, joined by the rail;
        // the reply entry and everyone else's replies follow them.
        final selfThread = state.selfThreadLength > 0;
        final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        final tail = state.selfThreadTail;
        final focalPosition = state.selfThreadLength - tail.length;
        String? position(int index) => selfThread && !state.hasMore && index > 0
            ? '$index/${state.selfThreadLength}'
            : null;
        final root =
            state.root ??
            (focal.post.replyToPostId.isEmpty ? focal : state.parent);
        final rootAuthorId =
            root != null &&
                (root.post.postId == focal.post.conversationId ||
                    identical(root, focal))
            ? root.post.author.userId
            : null;
        final last = tail.isEmpty ? focal : tail.last;
        // A phone's docked reply bar takes the author's next post.
        final canExtend =
            !phone &&
            selfThread &&
            !state.hasMore &&
            viewerUserId != null &&
            viewerUserId == rootAuthorId &&
            widget.onReply != null &&
            !replyKnownNotAllowed(last);
        final tailIds = {for (final v in tail) v.post.postId};
        final replies = _orderedReplies(context, state, exclude: tailIds);
        final sortByTop = state.sort == pb.ReplySort.REPLY_SORT_TOP;
        void onRelationship(graph.Relationship r) =>
            cubit.setAuthorHidden(r.userId, hidden: r.blocking || r.muting);
        Future<void> replyTo(pb.PostView view) async {
          final created = await context.push<pb.PostView>(
            AppRouter.composeReplyPath(view.post.postId),
          );
          if (created != null && !cubit.isClosed) {
            cubit.replyPosted(created);
          }
        }

        // Root above parent. A first-level reply has the same post as parent
        // and root: it is shown once.
        final isReply = focal.post.replyToPostId.isNotEmpty;
        final sameContext =
            isReply && focal.post.replyToPostId == focal.post.conversationId;
        Widget slot(
          pb.PostView? view,
          bool unavailable,
          String key, {
          bool before = false,
          bool after = false,
          String? threadPosition,
        }) => view != null
            ? _ContextPost(
                key: ValueKey('context-${view.post.postId}'),
                view: view,
                viewerUserId: viewerUserId,
                graphEnabled: graphEnabled,
                connectBefore: before,
                connectAfter: after,
                threadPosition: threadPosition,
              )
            : (unavailable
                  ? _Tombstone(key: ValueKey(key))
                  : const SizedBox.shrink());
        final contextSlots = <Widget>[
          if (isReply && !sameContext)
            slot(
              state.root,
              state.rootUnavailable,
              'root-unavailable',
              threadPosition: position(focalPosition - 2),
              after:
                  state.root != null &&
                  state.parent?.post.replyToPostId == state.root!.post.postId,
            ),
          if (isReply)
            slot(
              sameContext ? (state.parent ?? state.root) : state.parent,
              state.parentUnavailable || (sameContext && state.rootUnavailable),
              'parent-unavailable',
              threadPosition: position(focalPosition - 1),
              before:
                  !sameContext &&
                  state.root != null &&
                  state.parent?.post.replyToPostId == state.root!.post.postId,
              after:
                  (state.parent ?? (sameContext ? state.root : null))
                      ?.post
                      .postId ==
                  focal.post.replyToPostId,
            ),
        ];

        final dataSaver = context.select<DataUsageCubit?, bool>(
          (cubit) => cubit?.state.dataSaver ?? false,
        );
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            // Only this list's own scrolling (not nested scrollables, e.g. a
            // text field), prefetching like the feed does.
            if (n.depth == 0 &&
                n.metrics.maxScrollExtent > 0 &&
                n.metrics.pixels >=
                    kPrefetchFraction * n.metrics.maxScrollExtent) {
              cubit.loadMore();
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: cubit.refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              // Rows a screen below the fold are built already (as on Home),
              // so a reply's photo or video starts loading before it scrolls
              // in instead of popping in a second or two after it arrives.
              scrollCacheExtent: dataSaver
                  ? null
                  : const ScrollCacheExtent.viewport(1),
              slivers: [
                for (final widget in contextSlots)
                  SliverToBoxAdapter(child: widget),
                SliverToBoxAdapter(
                  child: Column(
                    key: ValueKey('focal-${focal.post.postId}'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (focal.post.replyToHandle.isNotEmpty &&
                          state.parent == null &&
                          state.root == null)
                        _ReplyingTo(handle: focal.post.replyToHandle),
                      BlockedPostGate(
                        authorId: focal.post.author.userId,
                        handle: focal.post.author.handle,
                        graphEnabled: graphEnabled,
                        child: ConversationRow(
                          connectBefore:
                              isReply &&
                              (state.parent ??
                                          (sameContext ? state.root : null))
                                      ?.post
                                      .postId ==
                                  focal.post.replyToPostId,
                          child: PostCard(
                            view: focal,
                            showMedia: widget.showMedia,
                            threadPosition: position(focalPosition),
                            focal: true,
                            viewerUserId: viewerUserId,
                            graphActionsEnabled: graphEnabled,
                            reportsEnabled: reportsEnabled,
                            engagementEnabled: engagementEnabled,
                            showReply: widget.onReply != null,
                            onReply:
                                widget.onReply != null &&
                                    widget.replyOpensComposer
                                ? () => unawaited(replyTo(focal))
                                : widget.onReply,
                            onShowReplies: _showReplies,
                            onDelete: cubit.deletePost,
                            onRelationshipChanged: onRelationship,
                          ),
                        ),
                      ),
                      for (final (i, view) in tail.indexed)
                        ConversationRow(
                          key: ValueKey('chain-${view.post.postId}'),
                          connectBefore: i > 0,
                          connectAfter: i + 1 < tail.length,
                          child: PostCard(
                            inConversation: true,
                            view: view,
                            threadPosition: position(focalPosition + i + 1),
                            viewerUserId: viewerUserId,
                            graphActionsEnabled: graphEnabled,
                            reportsEnabled: reportsEnabled,
                            engagementEnabled: engagementEnabled,
                            moderationControl: replyModeration,
                            onDelete: cubit.deletePost,
                            onRelationshipChanged: onRelationship,
                            onReply: () => replyTo(view),
                          ),
                        ),
                      if (canExtend)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: kFeedPostGutter,
                            vertical: AppSpacing.sm,
                          ),
                          child: AppPillButton(
                            label: 'Add to thread',
                            icon: DzIcons.plus,
                            variant: AppButtonVariant.outline,
                            onPressed: () => unawaited(replyTo(last)),
                          ),
                        ),
                      if (tail.isNotEmpty)
                        Divider(height: 1, color: AppPostDetail.rule(context)),
                      ?widget.inlineComposer,
                      ?widget.belowPost,
                      if (replies.isNotEmpty || state.hasMore)
                        _RepliesHeading(
                          key: _repliesHeading,
                          count: replies.length,
                          more: state.hasMore,
                          top: sortByTop,
                          onToggle: () {
                            unawaited(
                              cubit.changeSort(
                                sortByTop
                                    ? pb.ReplySort.REPLY_SORT_NEWEST
                                    : pb.ReplySort.REPLY_SORT_TOP,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                _nestedReplies(
                  entries: _threadReplyEntries(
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
                        if (state
                            .visibleSubRepliesFor(r.post.postId)
                            .isNotEmpty)
                          r.post.postId: state.visibleSubRepliesFor(
                            r.post.postId,
                          ),
                    },
                    subRepliesNextTokens: state.subRepliesNextTokens,
                    loadingSubReplies: state.loadingSubReplies,
                    failedSubReplies: state.failedSubReplies,
                    showContextChip: selfThread,
                  ),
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
                  moderation: replyModeration,
                  onDelete: cubit.deletePost,
                  onRelationship: onRelationship,
                  onReply: replyTo,
                ),
                SliverToBoxAdapter(
                  child: _Footer(
                    state: state,
                    // The chain's own replies are the conversation so far.
                    empty: replies.isEmpty && !selfThread,
                  ),
                ),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The replies [state] shows, without [exclude] (the author's chain under
/// the open post), in the order the sort asks for.
///
/// When server-side sort is active (TOP / NEWEST) and returned replies, the
/// server already returned the exact sorted page — never auto-drain every
/// page. Fall back to local sorting of the loaded replies when the initial
/// UNSPECIFIED load is active or when structured sort fell back to
/// client-side sorting (e.g. unbackfilled docs or nested reply view): newest
/// first, most liked first under Top (live like counts included).
List<pb.PostView> _orderedReplies(
  BuildContext context,
  ThreadState state, {
  Set<String> exclude = const {},
}) {
  final replies = [
    for (final reply in state.visibleReplies)
      if (!exclude.contains(reply.post.postId)) reply,
  ];
  if (state.sort != pb.ReplySort.REPLY_SORT_UNSPECIFIED &&
      !state.clientSorted) {
    return replies;
  }
  final sortByTop = state.sort == pb.ReplySort.REPLY_SORT_TOP;
  final engagement = sortByTop && isFeatureEnabled(context, kFeatureEngagement)
      ? context.read<EngagementCubit?>()?.state
      : null;
  int likes(pb.PostView view) {
    final entry = engagement?.entries[view.post.postId];
    return entry != null && entry.matches(view)
        ? entry.likeCount ?? view.post.likeCount.toInt()
        : view.post.likeCount.toInt();
  }

  replies.sort((a, b) {
    if (sortByTop) {
      final byLikes = likes(b).compareTo(likes(a));
      if (byLikes != 0) return byLikes;
    }
    final byTime = b.post.createdAt.toDateTime().compareTo(
      a.post.createdAt.toDateTime(),
    );
    return byTime == 0 ? b.post.postId.compareTo(a.post.postId) : byTime;
  });
  return replies;
}

/// Shared nested reply rows across Single Post, Thread, and Reply View.
Widget _nestedReplies({
  required List<_ReplyEntry> entries,
  required Set<String> sent,
  required ValueChanged<_MoreReplies> onMore,
  required String? rootAuthorId,
  required String? viewerUserId,
  required bool graphEnabled,
  required bool reportsEnabled,
  required bool engagementEnabled,
  required PostModerationControl? moderation,
  required Future<void> Function(String postId) onDelete,
  required ValueChanged<graph.Relationship> onRelationship,
  required Future<void> Function(pb.PostView view) onReply,
}) {
  return SliverList.builder(
    itemCount: entries.length,
    itemBuilder: (context, index) => switch (entries[index]) {
      _ReplyLine(:final view) && final line => _ThreadReplyTile(
        key: ValueKey('reply-${view.post.postId}'),
        line: line,
        first: index == 0,
        sent: sent.contains(view.post.postId),
        threadAuthor:
            rootAuthorId != null &&
            rootAuthorId.isNotEmpty &&
            view.post.author.userId == rootAuthorId,
        viewerUserId: viewerUserId,
        graphEnabled: graphEnabled,
        reportsEnabled: reportsEnabled,
        engagementEnabled: engagementEnabled,
        moderation: moderation,
        onDelete: onDelete,
        onRelationship: onRelationship,
        onReply: () => unawaited(onReply(view)),
      ),
      _MoreReplies(:final topId, :final hidden, :final failed) && final more =>
        _ShowMoreReplies(
          key: ValueKey('more-$topId'),
          hidden: hidden,
          failed: failed,
          onTap: () => onMore(more),
        ),
      _LoadingSubReplies(:final topId) => Padding(
        key: ValueKey('loading-sub-$topId'),
        padding: const EdgeInsetsDirectional.only(
          start: ConversationRow.textStart,
          top: 6,
          bottom: 6,
        ),
        child: const Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppSpinner(size: AppIconSize.sm),
        ),
      ),
    },
  );
}

class _RepliesHeading extends StatelessWidget {
  const _RepliesHeading({
    super.key,
    required this.count,
    required this.more,
    required this.top,
    required this.onToggle,
    this.showSort = true,
  });

  final int count;
  final bool more;
  final bool top;
  final VoidCallback onToggle;

  /// Offer Top / Newest (nothing to sort with no replies).
  final bool showSort;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = switch (count) {
      0 => 'Replies',
      1 when !more => '1 reply',
      _ => '$count${more ? '+' : ''} replies',
    };
    return Padding(
      key: const ValueKey('replies-heading'),
      padding: const EdgeInsets.fromLTRB(
        kFeedPostGutter,
        AppSpacing.sm,
        kFeedPostGutter,
        0,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            Semantics(
              header: true,
              child: Text(label, style: AppTextStyles.dzHeadingS(theme)),
            ),
            if (showSort)
              AppFilterPill(
                label: top ? 'Top' : 'Newest',
                selected: false,
                opens: true,
                onPressed: onToggle,
              ),
          ],
        ),
      ),
    );
  }
}
