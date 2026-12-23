part of 'thread_screen.dart';

class _ThreadView extends StatefulWidget {
  const _ThreadView({
    required this.postId,
    required this.fallbackBuilder,
    required this.inViewer,
    this.belowPost,
  });

  final String postId;
  final WidgetBuilder fallbackBuilder;
  final bool inViewer;
  final Widget? belowPost;

  @override
  State<_ThreadView> createState() => _ThreadViewState();
}

class _ThreadViewState extends State<_ThreadView> with WidgetsBindingObserver {
  late final LiveThreadPoller _poller;
  StreamSubscription<PushState>? _pushSub;
  StreamSubscription<PendingReply>? _replySub;
  int _lastPushReceived = 0;
  final _peopleLease = ContextPaneLease();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poller = LiveThreadPoller(
      onPoll: () => context.read<ThreadCubit>().silentRefresh(),
    )..setVisible(true);
    try {
      final push = context.read<PushCubit>();
      _lastPushReceived = push.state.received;
      _pushSub = push.stream.listen((state) {
        if (state.received > _lastPushReceived) {
          _lastPushReceived = state.received;
          _poller.onPush();
        }
      });
    } on Object {
      // Standalone widget tests may mount ThreadScreen without PushCubit.
    }
    try {
      // A reply with media sent in the background (its page closed at once):
      // taken in here once it exists, as a reply sent from this screen is.
      _replySub = context.read<ReplySender>().changes.listen((reply) {
        final created = reply.created;
        if (!mounted ||
            reply.status != PendingReplyStatus.sent ||
            created == null) {
          return;
        }
        final thread = context.read<ThreadCubit>();
        if (thread.isClosed ||
            !threadShowsPost(thread.state, reply.replyToPostId)) {
          return;
        }
        thread.replyPosted(created);
        _poller.onReplyPosted();
      });
    } on Object {
      // Standalone widget tests may mount ThreadScreen without ReplySender.
    }
  }

  /// Beside the post on a desktop: the people of its conversation.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.inViewer || !featureEnabledSnapshot(context, kFeatureGraph)) {
      return;
    }
    final cubit = context.read<ThreadCubit>();
    final graphRepository = context.read<GraphRepository?>();
    if (graphRepository == null) return;
    final viewerUserId = context.read<OnboardingBloc>().state.myUserId;
    _peopleLease.attach(
      context,
      AppRouter.postPath(widget.postId),
      (_) => ConversationPeopleCard(
        key: ObjectKey(cubit),
        cubit: cubit,
        graphRepository: graphRepository,
        viewerUserId: viewerUserId,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _poller.setVisible(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_pushSub?.cancel());
    unawaited(_replySub?.cancel());
    _peopleLease.dispose();
    _poller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<ThreadCubit, ThreadState>(
          listenWhen: (before, after) =>
              before.rootCommunity?.id != after.rootCommunity?.id,
          listener: (context, state) {
            final id = state.rootCommunity?.id;
            if (id != null) {
              unawaited(context.read<ThreadModerationCubit>().resolve(id));
            }
          },
        ),
        BlocListener<ThreadCubit, ThreadState>(
          listenWhen: (before, after) =>
              after.status == ThreadStatus.deleted &&
              before.status != ThreadStatus.deleted,
          listener: (context, state) => leavePostScreen(context),
        ),
        BlocListener<ThreadCubit, ThreadState>(
          listenWhen: (before, after) =>
              after.refreshError != null &&
              after.refreshError != before.refreshError,
          listener: (context, state) {
            final error = state.refreshError!;
            showAppSnack(context, threadRefreshErrorMessage(error));
            context.read<ThreadCubit>().refreshErrorShown();
          },
        ),
        BlocListener<ComposerCubit, ComposerState>(
          listenWhen: (before, after) =>
              (after.status == ComposerStatus.posted &&
                  before.status != ComposerStatus.posted) ||
              (after.error != null && after.error != before.error),
          listener: (context, state) {
            final thread = context.read<ThreadCubit>();
            final created = state.created;
            if (state.status == ComposerStatus.posted && created != null) {
              thread.replyPosted(created);
              _poller.onReplyPosted();
              // Cleared here, where it is always mounted, so a sent reply
              // never comes back as a draft (the field clears itself).
              context.read<ComposerCubit>().textChanged('');
              return;
            }
            final error = state.error;
            if (error == null) return;
            if (error is FeatureDisabledException) {
              thread.repliesBecameUnavailable();
            }
            if (error is NotFoundException) {
              // The post vanished under us: reload to the unavailable view.
              thread.load();
            }
            final focal = thread.state.focal;
            final communityName = focal != null && focal.post.hasCommunity()
                ? focal.post.community.name
                : '';
            showAppSnack(
              context,
              replyErrorMessage(error, communityName: communityName),
            );
            context.read<ComposerCubit>().errorShown();
          },
        ),
      ],
      child: BlocBuilder<ThreadCubit, ThreadState>(
        buildWhen: (before, after) => before.status != after.status,
        builder: (context, state) {
          if (state.status == ThreadStatus.disabled) {
            return widget.fallbackBuilder(context);
          }
          // The header lists the posts of a self-thread; it follows the
          // loaded chain, not only the status.
          final chain = context.select((ThreadCubit c) {
            final f = c.state.focal;
            final convId = f?.post.conversationId ?? '';
            final isNested =
                f != null &&
                f.post.replyToPostId.isNotEmpty &&
                convId.isNotEmpty &&
                convId != f.post.postId;
            return (
              length: c.state.selfThreadLength,
              handle: f?.post.author.handle,
              backToRootPostId: isNested ? convId : null,
            );
          });
          final header = !widget.inViewer;
          final phone =
              MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
          final content = Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: ShellGeometry.readableMaxWidth(context),
              ),
              child: switch (state.status) {
                ThreadStatus.loading ||
                ThreadStatus.deleted => const PostListSkeleton(
                  rows: 3,
                  semanticsLabel: 'Loading conversation',
                ),
                ThreadStatus.notFound => PostUnavailableView(
                  onHome: () => context.go(AppRouter.homePath),
                ),
                ThreadStatus.error => AppErrorView(
                  error: state.error!,
                  onRetry: context.read<ThreadCubit>().load,
                ),
                _ => _ThreadBody(
                  showMedia: header,
                  belowPost: widget.belowPost,
                ),
              },
            ),
          );
          final interceptDeepLinkBack =
              header && chain.backToRootPostId != null && !context.canPop();
          return PopScope(
            canPop: !interceptDeepLinkBack,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              final rootId = chain.backToRootPostId;
              if (rootId != null) {
                context.pushReplacement(AppRouter.postPath(rootId));
              }
            },
            child: Scaffold(
              appBar: phone || !header
                  ? null
                  : AppTopBar.of(
                      context,
                      title: 'Post',
                      subtitle: chain.length > 0
                          ? 'Thread · ${chain.length} posts'
                          : null,
                      onBack: () => leavePostScreen(context),
                      actions: [
                        if (chain.backToRootPostId case final rootId?)
                          AppPillButton(
                            key: const ValueKey('back-to-root-post'),
                            label: 'Back to Post',
                            icon: Icons.turn_left_rounded,
                            variant: AppButtonVariant.text,
                            onPressed: () =>
                                navigateBackToRootPost(context, rootId),
                          ),
                      ],
                    ),
              body: SafeArea(
                // The floating bar overlays the page: the scroll view runs
                // behind it and ends with the bar's inset.
                bottom: false,
                child: phone && header
                    ? Column(
                        children: [
                          PostPageHeader(
                            threadLength: chain.length,
                            authorHandle: chain.handle,
                            backToRootPostId: chain.backToRootPostId,
                          ),
                          Expanded(child: content),
                        ],
                      )
                    : content,
              ),
            ),
          );
        },
      ),
    );
  }
}
