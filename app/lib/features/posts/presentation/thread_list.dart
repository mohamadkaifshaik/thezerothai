part of 'thread_screen.dart';

class _ThreadBody extends StatefulWidget {
  const _ThreadBody();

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
    final compact = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final phoneThread =
        compact &&
        context.select((ThreadCubit c) => c.state.selfThreadLength > 0);
    // With engagement off, the dock is the only way to start a reply.
    if (phoneThread && isFeatureEnabled(context, kFeatureEngagement)) {
      return _ThreadList(replyInComposer: canReply);
    }
    final composer = _ReplyComposer(
      focusNode: _replyFocus,
      blocked: replyBlocked,
      blockedHint: blockedHint,
      compact: compact,
    );
    final list = _ThreadList(
      onReply: canReply ? _replyFocus.requestFocus : null,
      inlineComposer: canReply && !compact ? composer : null,
    );
    if (!compact || !canReply) return list;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(child: list),
          composer,
        ],
      ),
    );
  }
}

class _ThreadList extends StatefulWidget {
  const _ThreadList({
    this.onReply,
    this.inlineComposer,
    this.replyInComposer = false,
  });

  final bool replyInComposer;

  /// Reply on the open post; null leaves the default (opens the post).
  final VoidCallback? onReply;

  /// The reply composer placed right under the open post (wide screens).
  final Widget? inlineComposer;

  @override
  State<_ThreadList> createState() => _ThreadListState();
}

class _ThreadListState extends State<_ThreadList> {
  bool _topReplies = false;

  /// Phone thread: top-level replies whose folded replies are open, and the
  /// replies the viewer sent from here (tinted, "Sent").
  final _expanded = <String>{};
  final _sent = <String>{};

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
                onHide: (replyId) async {
                  cubit.hideReplyLocally(replyId);
                  final error = await moderation.hide(replyId);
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
        // A self-thread (PostThread mock): the open post and the author's
        // replies that continue it are one chain of equal cards joined by
        // the rail; the reply entry and everyone else's replies follow it.
        final selfThread = state.selfThreadLength > 0;
        final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        final phoneThread = phone && selfThread;
        final tail = state.selfThreadTail;
        final focalPosition = state.selfThreadLength - tail.length;
        String? position(int index) =>
            phone && selfThread && !state.hasMore && index > 0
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
        final canExtend =
            selfThread &&
            !state.hasMore &&
            viewerUserId != null &&
            viewerUserId == rootAuthorId &&
            (widget.onReply != null || widget.replyInComposer) &&
            !replyKnownNotAllowed(last);
        final tailIds = {for (final v in tail) v.post.postId};
        final postAndReplies = phone && !selfThread;
        final replies = [
          for (final reply in state.visibleReplies)
            if (!tailIds.contains(reply.post.postId)) reply,
        ];
        // When server-side sort is active (TOP / NEWEST), the server already
        // returned the exact sorted page — never auto-drain every page.
        // Only fall back to local sorting of the current page if the server
        // responded to a legacy UNSPECIFIED request.
        if (postAndReplies &&
            state.sort == pb.ReplySort.REPLY_SORT_UNSPECIFIED) {
          final engagement = _topReplies && engagementEnabled
              ? context.watch<EngagementCubit?>()?.state
              : null;
          int likes(pb.PostView view) {
            final entry = engagement?.entries[view.post.postId];
            return entry != null && entry.matches(view)
                ? entry.likeCount ?? view.post.likeCount.toInt()
                : view.post.likeCount.toInt();
          }

          replies.sort((a, b) {
            if (_topReplies) {
              final byLikes = likes(b).compareTo(likes(a));
              if (byLikes != 0) return byLikes;
            }
            final byTime = b.post.createdAt.toDateTime().compareTo(
              a.post.createdAt.toDateTime(),
            );
            return byTime == 0
                ? b.post.postId.compareTo(a.post.postId)
                : byTime;
          });
        }
        void onRelationship(graph.Relationship r) =>
            cubit.setAuthorHidden(r.userId, hidden: r.blocking || r.muting);
        Future<void> replyTo(pb.PostView view) async {
          final created = await context.push<pb.PostView>(
            AppRouter.composeReplyPath(view.post.postId),
          );
          if (created != null && !cubit.isClosed) {
            cubit.replyPosted(created);
            if (mounted && phoneThread) {
              setState(() => _sent.add(created.post.postId));
            }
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
                threadReferenceStyle: phoneThread,
              )
            : (unavailable
                  ? _Tombstone(key: ValueKey(key))
                  : const SizedBox.shrink());
        final contextSlots = <Widget>[
          if (isReply && !sameContext)
            _OpenPostHighlight(
              on: false,
              phoneThread: phoneThread,
              child: slot(
                state.root,
                state.rootUnavailable,
                'root-unavailable',
                threadPosition: position(focalPosition - 2),
                after:
                    state.root != null &&
                    state.parent?.post.replyToPostId == state.root!.post.postId,
              ),
            ),
          if (isReply)
            _OpenPostHighlight(
              on: false,
              phoneThread: phoneThread,
              child: slot(
                sameContext ? (state.parent ?? state.root) : state.parent,
                state.parentUnavailable ||
                    (sameContext && state.rootUnavailable),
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
            ),
        ];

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
                        child: _OpenPostHighlight(
                          // In a self-thread the open post is one of the
                          // chain's cards, told apart by a light tint.
                          on: selfThread,
                          phoneThread: phoneThread,
                          child: ConversationRow(
                            threadReferenceStyle: phoneThread,
                            connectBefore:
                                isReply &&
                                (state.parent ??
                                            (sameContext ? state.root : null))
                                        ?.post
                                        .postId ==
                                    focal.post.replyToPostId,
                            connectAfter: tail.isNotEmpty,
                            child: PostCard(
                              indentBody: true,
                              view: focal,
                              threadPosition: position(focalPosition),
                              threadReferenceStyle: phoneThread,
                              focal: !selfThread,
                              postDetailReferenceStyle: postAndReplies,
                              viewerUserId: viewerUserId,
                              graphActionsEnabled: graphEnabled,
                              reportsEnabled: reportsEnabled,
                              engagementEnabled: engagementEnabled,
                              // The action opens the composer on a phone
                              // self-thread and focuses it on other layouts.
                              showReply:
                                  widget.onReply != null ||
                                  widget.replyInComposer,
                              onReply: widget.replyInComposer
                                  ? () => replyTo(focal)
                                  : widget.onReply,
                              onDelete: cubit.deletePost,
                              onRelationshipChanged: onRelationship,
                            ),
                          ),
                        ),
                      ),
                      for (final (i, view) in tail.indexed)
                        _OpenPostHighlight(
                          on: false,
                          phoneThread: phoneThread,
                          child: KeyedSubtree(
                            key: ValueKey('chain-${view.post.postId}'),
                            child: ConversationRow(
                              connectBefore: true,
                              threadReferenceStyle: phoneThread,
                              connectAfter: i + 1 < tail.length,
                              child: PostCard(
                                indentBody: true,
                                view: view,
                                threadPosition: position(focalPosition + i + 1),
                                threadReferenceStyle: phoneThread,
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
                          ),
                        ),
                      // The box answers the last post, for the author
                      // (extending the thread) and everyone else alike.
                      if (phoneThread)
                        if (widget.replyInComposer &&
                            !replyKnownNotAllowed(last))
                          _ThreadReplyBox(onTap: () => unawaited(replyTo(last)))
                        else
                          Divider(height: 1, color: AppPostDetail.rule(context))
                      else if (canExtend)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: postCardGutterOf(context),
                            vertical: AppSpacing.sm,
                          ),
                          child: AppPillButton(
                            label: 'Add to thread',
                            icon: Icons.add,
                            variant: AppButtonVariant.outline,
                            onPressed: () => unawaited(replyTo(last)),
                          ),
                        ),
                      if (widget.inlineComposer case final composer?)
                        composer
                      else if (postAndReplies &&
                          (replies.isNotEmpty || state.hasMore))
                        _RepliesHeading(
                          top: _topReplies,
                          onToggle: () {
                            final nextTop = !_topReplies;
                            setState(() => _topReplies = nextTop);
                            unawaited(
                              cubit.changeSort(
                                nextTop
                                    ? pb.ReplySort.REPLY_SORT_TOP
                                    : pb.ReplySort.REPLY_SORT_NEWEST,
                              ),
                            );
                          },
                        )
                      else if (phoneThread)
                        if (replies.isNotEmpty || state.hasMore)
                          _ThreadRepliesHeading(
                            count: replies.length,
                            more: state.hasMore,
                          )
                        else
                          const SizedBox.shrink()
                      else if (!postAndReplies)
                        const Divider(height: 1),
                    ],
                  ),
                ),
                if (phoneThread)
                  _phoneReplies(
                    entries: _threadReplyEntries(
                      replies: replies,
                      chain: _threadChain([
                        ?state.root,
                        ?state.parent,
                        focal,
                        ...tail,
                      ]),
                      mine: _sent,
                      expanded: _expanded,
                    ),
                    sent: _sent,
                    onMore: (id) => setState(() => _expanded.add(id)),
                    rootAuthorId: rootAuthorId,
                    viewerUserId: viewerUserId,
                    graphEnabled: graphEnabled,
                    reportsEnabled: reportsEnabled,
                    engagementEnabled: engagementEnabled,
                    moderation: replyModeration,
                    onDelete: cubit.deletePost,
                    onRelationship: onRelationship,
                    onReply: replyTo,
                  )
                else
                  SliverList.builder(
                    itemCount: replies.length,
                    findChildIndexCallback: (key) {
                      if (key is! ValueKey<String>) return null;
                      final i = replies.indexWhere(
                        (r) => 'reply-${r.post.postId}' == key.value,
                      );
                      return i < 0 ? null : i;
                    },
                    itemBuilder: (context, index) {
                      final view = replies[index];
                      final before =
                          !postAndReplies &&
                          index > 0 &&
                          view.post.replyToPostId ==
                              replies[index - 1].post.postId;
                      final after =
                          !postAndReplies &&
                          index + 1 < replies.length &&
                          replies[index + 1].post.replyToPostId ==
                              view.post.postId;
                      final replyId = view.post.postId;
                      final loadedSubs = state.visibleSubRepliesFor(replyId);
                      final loadingSubs = state.loadingSubReplies.contains(
                        replyId,
                      );
                      final hasMoreSubs =
                          (state.subRepliesNextTokens[replyId] ?? '')
                              .isNotEmpty;
                      final directCount = view.post.replyCount.toInt();
                      final canExpandInline =
                          view.post.topReplyId.isEmpty &&
                          (directCount > 0 || loadedSubs.isNotEmpty);
                      return Column(
                        key: ValueKey('reply-$replyId'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!before &&
                              view.post.replyToPostId != focal.post.postId &&
                              view.post.replyToHandle.isNotEmpty)
                            _ReplyingTo(
                              handle: view.post.replyToHandle,
                              indented: after,
                            ),
                          InkWell(
                            onTap: () => context.pushReplacement(
                              AppRouter.postPath(replyId),
                            ),
                            child: ConversationRow(
                              connectBefore: before,
                              connectAfter: after || loadedSubs.isNotEmpty,
                              child: PostCard(
                                indentBody: postAndReplies || before || after,
                                replyReferenceStyle: postAndReplies,
                                view: view,
                                threadAuthor:
                                    rootAuthorId != null &&
                                    rootAuthorId.isNotEmpty &&
                                    view.post.author.userId == rootAuthorId,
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
                          ),
                          if (loadedSubs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: AppThread.nestedIndent,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final sub in loadedSubs.take(2))
                                    InkWell(
                                      key: ValueKey(
                                        'subreply-${sub.post.postId}',
                                      ),
                                      onTap: () => context.pushReplacement(
                                        AppRouter.postPath(sub.post.postId),
                                      ),
                                      child: PostCard(
                                        indentBody: true,
                                        replyReferenceStyle: postAndReplies,
                                        view: sub,
                                        threadAuthor:
                                            rootAuthorId != null &&
                                            rootAuthorId.isNotEmpty &&
                                            sub.post.author.userId ==
                                                rootAuthorId,
                                        viewerUserId: viewerUserId,
                                        graphActionsEnabled: graphEnabled,
                                        reportsEnabled: reportsEnabled,
                                        engagementEnabled: engagementEnabled,
                                        moderationControl: replyModeration,
                                        onDelete: cubit.deletePost,
                                        onRelationshipChanged: onRelationship,
                                        onReply: () => replyTo(sub),
                                      ),
                                    ),
                                  if (loadedSubs.length > 2 || hasMoreSubs)
                                    TextButton(
                                      key: ValueKey('subreply-deep-$replyId'),
                                      onPressed: () => context.pushReplacement(
                                        AppRouter.postPath(replyId),
                                      ),
                                      child: const Text('View full thread'),
                                    ),
                                ],
                              ),
                            ),
                          if (canExpandInline && loadedSubs.isEmpty)
                            loadingSubs
                                ? const Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      start: AppThread.moreIndent,
                                      top: 6,
                                      bottom: 6,
                                    ),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : _ShowMoreReplies(
                                    key: ValueKey('expand-sub-$replyId'),
                                    hidden: directCount,
                                    onTap: () =>
                                        unawaited(cubit.loadSubReplies(replyId)),
                                  ),
                          if (!after)
                            Divider(
                              height: 1,
                              color: postAndReplies
                                  ? AppPostDetail.rule(context)
                                  : null,
                            ),
                        ],
                      );
                    },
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

/// The phone thread's reply rows (screen 41).
Widget _phoneReplies({
  required List<_ReplyEntry> entries,
  required Set<String> sent,
  required ValueChanged<String> onMore,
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
      _MoreReplies(:final topId, :final hidden) => _ShowMoreReplies(
        key: ValueKey('more-$topId'),
        hidden: hidden,
        onTap: () => onMore(topId),
      ),
    },
  );
}

class _RepliesHeading extends StatelessWidget {
  const _RepliesHeading({required this.top, required this.onToggle});

  final bool top;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.brightness == Brightness.light
          ? AppPostDetail.repliesBackgroundLight
          : theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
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
                child: Text('Replies', style: AppTextStyles.dzButtonS(theme)),
              ),
              OutlinedButton(
                onPressed: onToggle,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: theme.brightness == Brightness.light
                      ? AppPalette.white
                      : theme.colorScheme.surface,
                  foregroundColor: theme.colorScheme.onSurface,
                  side: BorderSide(color: AppPostDetail.controlBorder(context)),
                  shape: const StadiumBorder(),
                  textStyle: AppTextStyles.dzMeta(theme)
                      .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(top ? 'Top' : 'Newest'),
                    const SizedBox(width: 6),
                    const Icon(Icons.keyboard_arrow_down, size: 14),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
