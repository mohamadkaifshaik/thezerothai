part of 'articles_screen.dart';

/// Whether [name] is on for the caller; false with no session above (some
/// reader tests mount the screen alone).
bool _readerFeature(BuildContext context, String name) => context.select(
  (OnboardingBloc? bloc) => bloc?.state.enabledFeatures.contains(name) ?? false,
);

/// The conversation of a published article on the phone reader: the
/// [ThreadCubit] of its post while replies are on (for the replies after
/// the article), and the post's [PostView] for the action pill.
///
/// As on the post page, a reply sent with media in the background is taken
/// in once it exists, and more replies load near the end of the scroll. With
/// replies off (or turned off by the server) the post comes from one
/// `GetPost` and [builder] gets `replies: false`. The reader records no
/// post open, as before.
class _ArticleConversation extends StatefulWidget {
  const _ArticleConversation({
    super.key,
    required this.postId,
    required this.builder,
  });

  final String postId;
  final Widget Function(BuildContext context, PostView? view, bool replies)
  builder;

  @override
  State<_ArticleConversation> createState() => _ArticleConversationState();
}

class _ArticleConversationState extends State<_ArticleConversation> {
  late final PostsRepository _posts;
  ThreadCubit? _thread;
  Future<PostView>? _plain;
  StreamSubscription<PendingReply>? _replySub;

  @override
  void initState() {
    super.initState();
    _posts = context.read<PostsRepository>();
    final repliesOn =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kPostsSubFeatureReplies,
        ) ??
        false;
    if (!repliesOn) return;
    final thread = _thread = ThreadCubit(
      postsRepository: _posts,
      postId: widget.postId,
    )..load();
    try {
      _replySub = context.read<ReplySender>().changes.listen((reply) {
        final created = reply.created;
        if (!mounted ||
            thread.isClosed ||
            reply.status != PendingReplyStatus.sent ||
            created == null ||
            !threadShowsPost(thread.state, reply.replyToPostId)) {
          return;
        }
        thread.replyPosted(created);
      });
    } on Object {
      // Reader tests may mount the screen without a ReplySender.
    }
  }

  @override
  void dispose() {
    unawaited(_replySub?.cancel());
    unawaited(_thread?.close());
    super.dispose();
  }

  Widget _withPlainPost(BuildContext context) {
    final plain = _plain ??= _posts.getPost(widget.postId);
    return FutureBuilder<PostView>(
      future: plain,
      builder: (context, snapshot) =>
          widget.builder(context, snapshot.data, false),
    );
  }

  bool _onScroll(ScrollNotification notification) {
    final thread = _thread;
    final metrics = notification.metrics;
    if (thread != null &&
        notification.depth == 0 &&
        metrics.axis == Axis.vertical &&
        metrics.maxScrollExtent > 0 &&
        metrics.pixels >= kPrefetchFraction * metrics.maxScrollExtent &&
        thread.state.status == ThreadStatus.ready) {
      unawaited(thread.loadMore());
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final thread = _thread;
    if (thread == null) return _withPlainPost(context);
    return BlocProvider<ThreadCubit>.value(
      value: thread,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: BlocBuilder<ThreadCubit, ThreadState>(
          buildWhen: (before, after) =>
              before.status != after.status ||
              !identical(before.focal, after.focal),
          builder: (context, state) {
            if (state.status == ThreadStatus.disabled) {
              return _withPlainPost(context);
            }
            return widget.builder(
              context,
              state.focal,
              state.status != ThreadStatus.notFound,
            );
          },
        ),
      ),
    );
  }
}

/// The phone reader's floating actions: Reply, Repost, Like (with their
/// counts), Bookmark and Share, the same [PostEngagementBar] as every post,
/// in a stadium that floats over the page. Share offers the article's link.
class _ArticleActionPill extends StatelessWidget {
  const _ArticleActionPill({
    required this.view,
    required this.onReply,
    this.shareUrl,
  });

  final PostView view;
  final VoidCallback onReply;
  final String? shareUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    const shape = StadiumBorder();
    return DecoratedBox(
      key: const ValueKey('article-action-pill'),
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: AppPalette.navyDeep.withValues(alpha: light ? .14 : .4),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: light
            ? AppPalette.white
            : theme.colorScheme.surfaceContainerHigh,
        shape: StadiumBorder(side: BorderSide(color: _readerRule(context))),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: PostEngagementBar(
            view: view,
            onReply: onReply,
            shareUrl: shareUrl,
            // The views stat stays on the post page: five actions fit.
            focal: true,
            layout: PostActionBarLayout.spread,
            postDetailReferenceStyle: true,
          ),
        ),
      ),
    );
  }
}

/// Where the article ends and its replies begin: a teal dot between two
/// hairlines.
class _ArticleEndMark extends StatelessWidget {
  const _ArticleEndMark();

  @override
  Widget build(BuildContext context) {
    final rule = Expanded(
      child: ColoredBox(
        color: _readerRule(context),
        child: const SizedBox(height: 1),
      ),
    );
    return Semantics(
      label: 'End of article',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Row(
          children: [
            rule,
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppPalette.teal,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(dimension: 6),
              ),
            ),
            rule,
          ],
        ),
      ),
    );
  }
}
