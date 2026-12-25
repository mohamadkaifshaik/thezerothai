part of 'profile_screen.dart';

/// The id of the Posts tab: the default selection, and the tab whose cubit
/// the Pinned row filters.
const _postsTabId = 'posts';

/// Their reposts: opened from a menu, never offered as a tab.
const kProfileRepostsTab = 'reposts';

/// The id of the Media tab, whose feed band B's media strip shows (T8c).
const _mediaTabId = 'media';

/// The id of the Plans tab, the one that is not a feed of posts.
const _plansTabId = 'plans';

/// One tab of the profile: everything the scroll scaffold needs to show it.
/// The tab list is data, so another tab is one more entry in
/// [_profileTabSpecs], with no change to the scroll structure (added
/// Reposts and Media that way).
@immutable
class _ProfileTabSpec {
  const _ProfileTabSpec({
    required this.id,
    required this.label,
    required this.feedFor,
    required this.emptyTitle,
    this.emptySubtitle,
    this.ownPosts = false,
    this.showsPinned = false,
    this.requiresProfileTabs = false,
    this.fillViewport = false,
  });

  const _ProfileTabSpec.plans()
    : id = _plansTabId,
      label = 'Plans',
      feedFor = null,
      emptyTitle = null,
      emptySubtitle = null,
      ownPosts = false,
      showsPinned = false,
      requiresProfileTabs = false,
      fillViewport = false;

  /// Stable id: keys the tab's cubit, its scroll offset and its widgets.
  final String id;
  final String label;

  /// The cached feed this tab shows for a profile's user id; null for Plans,
  /// which shows none.
  final FeedKey Function(String userId)? feedFor;
  final String Function({required bool own, required String handle})?
  emptyTitle;

  /// One line of guidance under [emptyTitle]; null for none.
  final String Function({required bool own, required String handle})?
  emptySubtitle;

  /// The own profile's pending posts and "Write a post" belong to this tab.
  final bool ownPosts;

  /// The Pinned row sits above this tab's posts, and the post it shows
  /// is left out of them.
  final bool showsPinned;

  /// A tab the server serves only while `profile_tabs` is on for the caller
  /// (Reposts, Media). It is listed only with the flag, and a FEATURE_DISABLED
  /// answer for it drops every such tab (see [_ProfilePostsState]). Its pages
  /// can be short or empty while a next page exists, so its feed follows the
  /// token (`TimelineFeedView.fillViewport`).
  final bool requiresProfileTabs;

  /// Filtered timelines can return a short or empty page with more results.
  final bool fillViewport;
}

/// The tabs for the enabled sub-features, in display order: Posts,
/// Plans (`beacons`), Media (`profile_tabs`), then Articles (the base `posts`
/// capability). Reposts (`profile_tabs`) come last, and only once they were
/// asked for ([showReposts], from a menu).
List<_ProfileTabSpec> _profileTabSpecs({
  required bool showProfileTabs,
  required bool showPlans,
  bool showReposts = false,
}) => [
  _ProfileTabSpec(
    id: _postsTabId,
    label: 'Posts',
    feedFor: (userId) => FeedKey.user(userId),
    emptyTitle: ({required own, required handle}) =>
        own ? "You haven't posted yet" : "@$handle hasn't posted yet",
    ownPosts: true,
    showsPinned: true,
  ),
  if (showPlans) const _ProfileTabSpec.plans(),
  if (showProfileTabs) ...[
    _ProfileTabSpec(
      id: _mediaTabId,
      label: 'Media',
      feedFor: (userId) => FeedKey.user(userId, tab: UserFeedTab.media),
      emptyTitle: ({required own, required handle}) => own
          ? "You haven't shared any images yet"
          : "@$handle hasn't shared any images yet",
      emptySubtitle: ({required own, required handle}) => own
          ? 'Posts with your images will be listed here.'
          : 'Posts with their images will be listed here.',
      requiresProfileTabs: true,
      fillViewport: true,
    ),
  ],
  _ProfileTabSpec(
    id: 'articles',
    label: 'Articles',
    fillViewport: true,
    feedFor: (userId) => FeedKey.user(userId, tab: UserFeedTab.articles),
    emptyTitle: ({required own, required handle}) => own
        ? "You haven't published any articles yet"
        : "@$handle hasn't published any articles yet",
    emptySubtitle: ({required own, required handle}) => own
        ? 'Articles you publish will be listed here.'
        : 'Articles they publish will be listed here.',
  ),
  if (showProfileTabs && showReposts)
    _ProfileTabSpec(
      id: kProfileRepostsTab,
      label: 'Reposts',
      feedFor: (userId) => FeedKey.user(userId, tab: UserFeedTab.reposts),
      emptyTitle: ({required own, required handle}) =>
          own ? "You haven't reposted yet" : "@$handle hasn't reposted yet",
      emptySubtitle: ({required own, required handle}) => own
          ? 'Posts you repost will be listed here.'
          : 'Posts they repost will be listed here.',
      requiresProfileTabs: true,
      fillViewport: true,
    ),
];

/// Header + Posts, Plans, Media and Articles, and Reposts once asked for. Plans needs `beacons`,
/// Reposts and Media `profile_tabs`. Each tab of posts is its own cached
/// feed (`FeedKey.user(uid, tab: ...)`) with its own cursor and tokens, so a
/// token never travels to another tab. When the
/// viewer blocks the author the feed is not even requested: a banner offers
/// "Show posts" (computed from the local relationship).
///
/// If the server still answers a Reposts or Media call with FEATURE_DISABLED
/// `profile_tabs` (the flag turned off since `GetMe`), the screen drops those
/// tabs and shows Posts and Articles; the repository sends nothing more for
/// them until the next `GetMe`.
///
/// Scrolling: one `NestedScrollView`. The header scrolls away, the
/// tab bar pins under the app bar, and a TabBarView supports swiping.
/// Unopened tabs load on selection; each tab keeps its own offset and its own
/// cubit, which this state holds, so switching back shows the same rows
/// without a request.
class _ProfilePosts extends StatefulWidget {
  const _ProfilePosts({
    required this.state,
    required this.outer,
    required this.nameKey,
    required this.location,
    this.tab,
  });

  final ProfileState state;
  final ScrollController outer;
  final Key nameKey;

  /// The page's route, for the context pane's lease.
  final String location;

  /// The tab to open on, by id; null for the first.
  final String? tab;

  @override
  State<_ProfilePosts> createState() => _ProfilePostsState();
}

class _ProfilePostsState extends State<_ProfilePosts> {
  bool _showBlockedPosts = false;

  /// Pull-to-refresh: the header (counts, bio, relationship) and the selected
  /// tab's feed together, so neither is left stale by the other.
  Future<void> _refreshAll(TimelineCubit feed) async {
    final profile = context.read<ProfileCubit>();
    await Future.wait([
      profile.refresh(),
      if (_tabId == _plansTabId) ?_past?.load() else feed.refresh(),
    ]);
  }

  /// The plans that are over, read when the Plans tab is first opened; the
  /// ones to come arrive with the profile.
  PastPlansCubit? _past;

  PastPlansCubit _pastFor(BuildContext context, identity.Profile profile) =>
      _past ??= PastPlansCubit(
        context.read<BeaconsRepository>(),
        profile.userId,
      )..load();

  void _reloadPlans() {
    if (!mounted) return;
    unawaited(_profileCubit.loadHosted());
    unawaited(_past?.load());
  }

  /// Opens a page of plans and reads them again: they may have changed.
  Future<void> _openPlans(String path) async {
    await context.push(path);
    _reloadPlans();
  }

  void _openPlan(beacons.BeaconView view) =>
      unawaited(_openPlans(AppRouter.planPath(view.beacon.beaconId)));

  /// The next plan of someone else, for above their posts or beside them.
  static beacons.BeaconView? _hostingNext(ProfileState state) =>
      state.isOwnProfile ? null : state.hosted?.views.firstOrNull;

  /// The selected tab, by [_ProfileTabSpec.id] and not by position: the tab
  /// list changes length with the flags, and a missing id falls back to the
  /// first tab (Posts).
  late String _tabId = widget.tab ?? _postsTabId;

  /// The reposts were asked for: they stay a tab of this visit.
  late bool _repostsAsked = widget.tab == kProfileRepostsTab;

  /// The server refused a `profile_tabs` tab although `GetMe` listed the
  /// flag: Reposts and Media are left out for the rest of this screen.
  bool _profileTabsRefused = false;

  /// One cubit per tab that was opened, by tab id: created on first open
  /// (0 requests for a tab nobody opens), closed with the screen.
  final Map<String, TimelineCubit> _cubits = {};

  /// The profile's Pinned row, created on the first build that shows
  /// posts (never while the blocked banner stands in for them) and told about
  /// every change of the profile's `pinned_post_id`.
  PinnedPostCubit? _pinned;
  StreamSubscription<PinnedPostState>? _pinnedSub;

  /// Pin / Unpin from the own profile's post menus.
  PostPinCubit? _postPin;

  @override
  void didUpdateWidget(_ProfilePosts oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pin = widget.state.profile?.pinnedPostId;
    if (pin != oldWidget.state.profile?.pinnedPostId) _pinned?.pinChanged(pin);
  }

  /// The desktop media strip, lent to the side column over this
  /// state's own Media tab feed: the pane sends no call of its own, and the
  /// Media tab opened later (or before) reuses the same feed.
  final _paneLease = ContextPaneLease();

  /// Bumped when something the strip reads changes outside a cubit (the
  /// blocked banner's Show posts, a refused `profile_tabs`): the page's own
  /// `setState` does not rebuild the pane.
  final _paneGate = ValueNotifier<int>(0);

  /// The page's profile, read once for the pane (which builds outside this
  /// page, possibly after it is gone).
  late ProfileCubit _profileCubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profileCubit = context.read<ProfileCubit>();
    _paneLease.attach(context, widget.location, _pane);
  }

  /// What the side column shows of the profile: their next plan, their
  /// photos and people like them.
  Widget _pane(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      BlocBuilder<ProfileCubit, ProfileState>(
        bloc: _profileCubit,
        builder: (context, state) => switch (_hostingNext(state)) {
          final view? when mounted => HostingNextCard(
            view: view,
            onOpen: () => _openPlan(view),
            onJoined: _reloadPlans,
          ),
          _ => const SizedBox.shrink(),
        },
      ),
      _mediaStrip(context),
      if (!_profileCubit.state.isOwnProfile)
        SimilarPeopleCard(userId: _profileCubit.state.profile!.userId),
    ],
  );

  /// The strip, or nothing when it cannot show: Reposts and Media off or
  /// refused, the posts hidden behind the blocked banner, or (another
  /// person's profile) protected posts. Their Media feed is asked for only
  /// once none of these holds.
  Widget _mediaStrip(BuildContext _) => ValueListenableBuilder<int>(
    valueListenable: _paneGate,
    builder: (_, _, _) => BlocBuilder<ProfileCubit, ProfileState>(
      bloc: _profileCubit,
      builder: (paneContext, state) {
        final profile = state.profile;
        if (!mounted ||
            profile == null ||
            _profileTabsRefused ||
            !isFeatureEnabled(paneContext, kFeatureProfileTabs)) {
          return const SizedBox.shrink();
        }
        if ((state.relationship?.blocking ?? false) && !_showBlockedPosts) {
          return const SizedBox.shrink();
        }
        final posts = _cubits[_postsTabId];
        if (state.isOwnProfile || posts == null) return _strip(profile);
        // Another person's posts may be protected from the viewer: the
        // Posts feed says so first, and then there is nothing to ask.
        return BlocBuilder<TimelineCubit, TimelineState>(
          bloc: posts,
          buildWhen: (a, b) =>
              a.authorProtected != b.authorProtected ||
              (a.status == TimelineStatus.loading) !=
                  (b.status == TimelineStatus.loading),
          builder: (paneContext, timeline) {
            if (timeline.authorProtected) return const SizedBox.shrink();
            if (timeline.status == TimelineStatus.loading) {
              return const ProfileMediaStripPlaceholder();
            }
            return _strip(profile);
          },
        );
      },
    ),
  );

  Widget _strip(identity.Profile profile) {
    final media = _cubitFor(
      context,
      _profileTabSpecs(
        showProfileTabs: true,
        showPlans: false,
      ).firstWhere((spec) => spec.id == _mediaTabId),
      userId: profile.userId,
      viewerUserId: context.read<OnboardingBloc>().state.myUserId,
    );
    return BlocConsumer<TimelineCubit, TimelineState>(
      bloc: media,
      listenWhen: (_, after) => _refusedProfileTabs(after),
      listener: (_, _) => _dropProfileTabs(),
      builder: (paneContext, timeline) => ProfileMediaStrip(
        state: timeline,
        onOpen: (tile) => paneContext.push(
          AppRouter.postPhotoPath(tile.postId, tile.index + 1),
        ),
        // Hidden while Media is the tab shown (it would do nothing there).
        onSeeAll: _tabId == _mediaTabId ? null : () => _selectTab(_mediaTabId),
      ),
    );
  }

  /// Selects the tab [id] (from the tab bar, or See all in the pane); the
  /// pane hears of it, since its See all follows the selection.
  void _selectTab(String id) {
    if (!mounted || id == _tabId) return;
    setState(() {
      _tabId = id;
      _repostsAsked |= id == kProfileRepostsTab;
    });
    _paneGate.value++;
  }

  /// The server refused a `profile_tabs` tab: Reposts and Media go for the
  /// rest of this screen, from the tabs and the pane.
  void _dropProfileTabs() {
    if (!mounted || _profileTabsRefused) return;
    setState(() {
      _profileTabsRefused = true;
      _tabId = _postsTabId;
    });
    _paneGate.value++;
  }

  @override
  void dispose() {
    _paneLease.dispose();
    _paneGate.dispose();
    for (final cubit in _cubits.values) {
      unawaited(cubit.close());
    }
    unawaited(_pinnedSub?.cancel());
    unawaited(_pinned?.close());
    unawaited(_postPin?.close());
    unawaited(_past?.close());
    super.dispose();
  }

  /// The one [PinnedPostCubit] of this profile. The post it covers (loading
  /// or shown) is kept out of the Posts tab's rows, so it is never repeated
  /// below the Pinned row.
  PinnedPostCubit _pinnedFor(BuildContext context, identity.Profile profile) {
    final existing = _pinned;
    if (existing != null) return existing;
    final profileCubit = context.read<ProfileCubit>();
    final cubit = PinnedPostCubit(
      posts: context.read<PostsRepository>(),
      // The deleted post can only be the viewer's own: the header's count
      // and pin follow at once (the server unpins in a job).
      onDeleted: () {
        if (!profileCubit.isClosed) profileCubit.pinnedPostDeleted();
      },
    );
    _pinnedSub = cubit.stream.listen(
      (pinned) => _cubits[_postsTabId]?.setExcludedPostId(pinned.coveredPostId),
    );
    cubit.pinChanged(profile.pinnedPostId);
    return _pinned = cubit;
  }

  /// The own profile's Pin / Unpin cubit; a saved change reaches the session's
  /// own profile (`OnboardingProfileUpdated`) and this profile's header.
  PostPinCubit _postPinFor(BuildContext context) {
    final existing = _postPin;
    if (existing != null) return existing;
    final profileCubit = context.read<ProfileCubit>();
    final onboarding = context.read<OnboardingBloc>();
    return _postPin = PostPinCubit(
      identityRepository: context.read<IdentityRepository>(),
      onProfileUpdated: (profile) {
        onboarding.add(OnboardingProfileUpdated(profile));
        if (!profileCubit.isClosed) profileCubit.profileUpdated(profile);
      },
    );
  }

  TimelineCubit _cubitFor(
    BuildContext context,
    _ProfileTabSpec spec, {
    required String userId,
    required String? viewerUserId,
  }) {
    final profileCubit = context.read<ProfileCubit>();
    GraphRepository? graph;
    try {
      graph = context.read<GraphRepository>();
    } on ProviderNotFoundException {
      graph = null;
    }
    return _cubits.putIfAbsent(
      spec.id,
      () =>
          TimelineCubit(
              feed: spec.feedFor!(userId),
              timeline: context.read<TimelineRepository>(),
              posts: context.read<PostsRepository>(),
              viewerUserId: viewerUserId,
              // An undone repost leaves the tab.
              engagement: _engagementOrNull(context),
              relationshipChanges: graph == null
                  ? null
                  : relationshipChangesOf(graph),
              // The header's post count follows a delete at once (a deleted post
              // can only be the viewer's own).
              onPostDeleted: (_) {
                if (!profileCubit.isClosed) profileCubit.postDeleted();
              },
            )
            ..setExcludedPostId(
              spec.showsPinned ? _pinned?.state.coveredPostId : null,
            )
            ..load(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final profile = state.profile!;
    final viewerUserId = context.read<OnboardingBloc>().state.myUserId;
    final blocked = state.relationship?.blocking ?? false;
    final showPlans = !blocked && isFeatureEnabled(context, kFeatureBeacons);
    final header = _header(
      context,
      state,
      nameKey: widget.nameKey,
      onPlansHosted: showPlans ? () => _selectTab(_plansTabId) : null,
      onReposts:
          isFeatureEnabled(context, kFeatureProfileTabs) && !_profileTabsRefused
          ? () => _selectTab(kProfileRepostsTab)
          : null,
    );
    final specs = _profileTabSpecs(
      showProfileTabs:
          isFeatureEnabled(context, kFeatureProfileTabs) &&
          !_profileTabsRefused,
      showPlans: showPlans,
      showReposts: _repostsAsked,
    );
    final tab = math.max(0, specs.indexWhere((s) => s.id == _tabId));
    final spec = specs[tab];
    final canCompose = canComposeAt(context, AppRouter.homePath);
    Widget pager({
      required Widget Function(BuildContext context, _ProfileTabSpec tab)
      bodyBuilder,
      Future<void> Function()? onRefresh,
    }) => _ProfileTabPager(
      key: ValueKey(specs.map((tab) => tab.id).join(',')),
      specs: specs,
      selectedId: spec.id,
      outer: widget.outer,
      header: header,
      onChanged: _selectTab,
      hasOpened: (id) =>
          id == _plansTabId ? _past != null : _cubits.containsKey(id),
      bodyBuilder: bodyBuilder,
      onRefresh: onRefresh,
    );

    if (blocked && !_showBlockedPosts) {
      return pager(
        bodyBuilder: (context, page) => CustomScrollView(
          key: PageStorageKey('profile-${profile.userId}-${page.id}'),
          slivers: [
            SliverOverlapInjector(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            ),
            SliverToBoxAdapter(
              child: _BlockedPostsBanner(
                handle: profile.handle,
                onShow: () {
                  setState(() => _showBlockedPosts = true);
                  _paneGate.value++;
                },
              ),
            ),
            const ShellBottomInsetSliver(),
          ],
        ),
      );
    }

    // On Plans the Posts feed still says whether the account is protected.
    final cubit = _cubitFor(
      context,
      spec.feedFor == null ? specs.first : spec,
      userId: profile.userId,
      viewerUserId: viewerUserId,
    );
    // A protected account's posts: the server's `author_protected` answer
    // replaces the tabs, the pin and the cached feeds with one view.
    // Nothing below is built then, so a stale pinned id costs no GetPost.
    Widget tabbed() {
      final profileCubit = context.read<ProfileCubit>();
      final pinned = _pinnedFor(context, profile);
      // Pin / Unpin on the own profile. Unpin (a clear) is offered whatever the
      // flags are; Pin (a set) needs `profile_extras`
      // on for the viewer. The Pinned row itself renders whatever the flags are.
      final isOwn = state.isOwnProfile;
      final pinEnabled =
          isOwn && isFeatureEnabled(context, kFeatureProfileExtras);
      final postPin = _postPinFor(context);
      return BlocListener<TimelineCubit, TimelineState>(
        bloc: cubit,
        listenWhen: (before, after) =>
            spec.requiresProfileTabs && _refusedProfileTabs(after),
        listener: (context, _) => _dropProfileTabs(),
        child: pager(
          onRefresh: () => _refreshAll(cubit),
          bodyBuilder: (context, page) {
            if (page.feedFor == null) return _plansPage(context, state);
            final pageCubit = _cubitFor(
              context,
              page,
              userId: profile.userId,
              viewerUserId: viewerUserId,
            );
            final ownPosts = state.isOwnProfile && page.ownPosts;
            final scrollKey = PageStorageKey<String>(
              'profile-${profile.userId}-${page.id}',
            );
            return BlocProvider<TimelineCubit>.value(
              key: ValueKey('profile-posts-${profile.userId}-${page.id}'),
              value: pageCubit,
              child: _withPinControl(
                postPin,
                own: isOwn,
                canPin: pinEnabled,
                pinnedPostId: profile.pinnedPostId,
                builder: (pinControl) {
                  // The request can outlive this screen: guard the cubit, not
                  // context.
                  void onRelationshipChanged(graph.Relationship relationship) {
                    if (!profileCubit.isClosed) {
                      profileCubit.relationshipChanged(relationship);
                    }
                  }

                  Widget feed({required bool pinCovered}) => TimelineFeedView(
                    nested: true,
                    fillViewport: page.fillViewport,
                    // Media tab: responsive square media grid (3 cols on phone,
                    // 4 cols on tablet/desktop); falls back to post rows when
                    // no image thumbnails exist yet.
                    entriesSliverBuilder: page.id == _mediaTabId
                        ? (context, entries, width) =>
                              profileMediaTiles(entries, max: 1).isNotEmpty
                              ? ProfileMediaGridSliver(
                                  entries: entries,
                                  onOpen: (tile) => context.push(
                                    AppRouter.postPhotoPath(
                                      tile.postId,
                                      tile.index + 1,
                                    ),
                                  ),
                                )
                              : null
                        : null,
                    scrollViewKey: scrollKey,
                    newPostsPillTop: NewPostsPill.top,
                    endLabel: FeedEndMarker.profileEnd,
                    viewerUserId: viewerUserId,
                    headerSlivers: [
                      if (page.id == _postsTabId &&
                          !shellSideColumnBeside(context))
                        if (_hostingNext(state) case final view?)
                          SliverToBoxAdapter(
                            child: HostingNext(
                              view: view,
                              onOpen: () => _openPlan(view),
                              onJoined: _reloadPlans,
                            ),
                          ),
                      if (page.showsPinned)
                        SliverToBoxAdapter(
                          child: PinnedPostSection(
                            cubit: pinned,
                            viewerUserId: viewerUserId,
                            onRelationshipChanged: onRelationshipChanged,
                            pinControl: pinControl,
                          ),
                        ),
                    ],
                    emptyTitle: page.emptyTitle!(
                      own: state.isOwnProfile,
                      handle: profile.handle,
                    ),
                    emptySubtitle: page.emptySubtitle?.call(
                      own: state.isOwnProfile,
                      handle: profile.handle,
                    ),
                    emptyAction: ownPosts && canCompose
                        ? AppPillButton(
                            label: 'Write a post',
                            compact: true,
                            onPressed: () =>
                                context.push(AppRouter.composePath),
                          )
                        : null,
                    // Only post here is the one in the Pinned row above.
                    hideEmptyState: pinCovered,
                    showPending: ownPosts,
                    pendingAuthorId: viewerUserId,
                    hideAuthorsOnRelationship: false,
                    onRelationshipChanged: onRelationshipChanged,
                    pinControl: pinControl,
                  );

                  if (!page.showsPinned) return feed(pinCovered: false);
                  return BlocBuilder<PinnedPostCubit, PinnedPostState>(
                    bloc: pinned,
                    buildWhen: (before, after) =>
                        (before.coveredPostId != null) !=
                        (after.coveredPostId != null),
                    builder: (context, pinnedState) =>
                        feed(pinCovered: pinnedState.coveredPostId != null),
                  );
                },
              ),
            );
          },
        ),
      );
    }

    if (state.isOwnProfile) return tabbed();
    return BlocBuilder<TimelineCubit, TimelineState>(
      bloc: cubit,
      buildWhen: (before, after) =>
          before.authorProtected != after.authorProtected,
      builder: (context, timeline) {
        if (!timeline.authorProtected) return tabbed();
        return _ProfileScrollScaffold(
          outer: widget.outer,
          header: header,
          tabBar: null,
          onRefresh: () => _refreshAll(cubit),
          body: CustomScrollView(
            key: PageStorageKey<String>('profile-${profile.userId}-protected'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: ProtectedPostsView(handle: profile.handle),
              ),
              const ShellBottomInsetSliver(),
            ],
          ),
        );
      },
    );
  }

  Widget _plansPage(BuildContext context, ProfileState state) {
    final profile = state.profile!;
    final past = _pastFor(context, profile);
    return CustomScrollView(
      key: PageStorageKey<String>('profile-${profile.userId}-$_plansTabId'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverPadding(
            padding: EdgeInsets.symmetric(
              horizontal: ShellGeometry.readableInset(
                context,
                constraints.crossAxisExtent,
              ),
            ),
            sliver: ProfilePlansSliver(
              upcoming: state.hosted?.views,
              upcomingError: state.hostedError,
              past: past,
              own: state.isOwnProfile,
              handle: profile.handle,
              onRetry: _reloadPlans,
              onOpen: _openPlan,
              onNewPlan: () => unawaited(_openPlans(AppRouter.planNewPath)),
            ),
          ),
        ),
        const ShellBottomInsetSliver(),
      ],
    );
  }

  /// The tab's cubit holds a FEATURE_DISABLED `profile_tabs` answer, as the
  /// blocking error (nothing cached) or as the notice over cached rows.
  static bool _refusedProfileTabs(TimelineState state) {
    bool refused(Object? error) =>
        error is FeatureDisabledException &&
        error.feature == kFeatureProfileTabs;
    return refused(state.error) || refused(state.notice);
  }

  /// Builds the tab body with the Pin / Unpin control of the own profile
  /// ([own]; the control is null on anyone else's profile, so the cards offer
  /// no pin rows). [canPin] (`profile_extras` on for the viewer) and no
  /// refusal by the server (this cubit's request, or an earlier one this
  /// session: `IdentityRepository.profileExtrasRefused`, read only when
  /// [canPin]) decide whether "Pin to your profile" is offered; "Unpin from
  /// profile" never depends on them. The wrapper is
  /// always there, so the feed view keeps its state when the flag changes
  /// while the screen is open.
  Widget _withPinControl(
    PostPinCubit cubit, {
    required bool own,
    required bool canPin,
    required String pinnedPostId,
    required Widget Function(PostPinControl? control) builder,
  }) {
    return BlocBuilder<PostPinCubit, PostPinState>(
      bloc: cubit,
      builder: (context, pinState) => builder(
        own
            ? PostPinControl(
                pinnedPostId: pinnedPostId,
                onPin: cubit.pin,
                onUnpin: cubit.unpin,
                canPin:
                    canPin &&
                    !pinState.refused &&
                    !context.read<IdentityRepository>().profileExtrasRefused,
              )
            : null,
      ),
    );
  }
}
