import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/telemetry/analytics_event.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../engagement/presentation/widgets/history_post_list.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/widgets/user/follow_button.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../../graph/data/graph_repository.dart';
import '../../posts/data/posts_repository.dart' show PostsRepository;
import '../../graph/presentation/bloc/relationship_cubit.dart';
import '../../graph/presentation/widgets/user_list_row.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import 'widgets/search/plan_search_results.dart';
import '../data/search_repository.dart';
import '../domain/search_feature_flags.dart';
import '../domain/search_query.dart';
import '../domain/search_results_tab.dart';
import '../domain/search_routes.dart';
import 'bloc/search_results_cubit.dart';
import 'bloc/search_results_state.dart';
import 'widgets/search/app_search_field.dart';
import 'widgets/search/search_directory_tabs.dart';
import 'widgets/search/search_results_phone.dart';
import 'widgets/search/search_status_views.dart';

export 'widgets/search/search_status_views.dart'
    show kSearchUnavailableTitle, kSearchUnavailableBody;
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';

/// Copy of the results screen (our own wording).
const kSearchPostsHintTitle = 'Search posts by #hashtag';
const kSearchPostsHintBody =
    'Search for words is not available yet. Try a hashtag like #name for '
    'posts, or a handle like @name for people.';
const kSearchPeopleTooShortTitle = 'Type at least 2 characters';
const kSearchPeopleTooShortBody = 'People are found by the start of a handle.';
const kSearchInvalidTitle = "That search isn't valid";
const kSearchInvalidBody = 'Try a handle like @name or a hashtag like #name.';

/// The note under the Top rows: a way to the newest posts.
const kSeeLatestLabel = 'See latest';

/// Rows of Top's people preview (the mocks show two or three).
const kSearchPeoplePreviewRows = 3;

/// `/search?q=<query>&tab=top|latest|people|media`: the
/// results of one query in four tabs. Display only: every tab owns a
/// [SearchResultsCubit].
///
/// - **Tabs.** Top · Latest · People · Media in an [AppTabBar]; the default is
///   Top, or People for an `@handle` query (`SearchResultsTab.fromQuery`).
///   A tab asks the server the first time it is selected and then keeps its
///   rows and scroll position while another is in front (session memory,
///   nothing persisted).
/// - **Posts** use [HistoryPostList] for refresh, errors and paging. Phones
///   show compact text rows on Top and Latest and keep full cards on Media.
/// - **People** are [UserListRow]s (Follow with the `graph` flag), one page.
/// - **Words instead of a call** for a query that cannot be searched: "Search
///   posts by #hashtag" on the post tabs, "Type at least 2 characters" on
///   People for a one-letter query.
/// - **Errors.** FEATURE_DISABLED is "not available" (no Retry), a
///   rate limit says so and offers Retry unless the limit is daily, anything
///   else gets the shared error view with Retry.
class SearchResultsScreen extends StatefulWidget {
  const SearchResultsScreen({
    super.key,
    required this.query,
    this.initialTab = SearchResultsTab.top,
  });

  /// The raw query of the URL (`#launch`, `@bob`, `launch`).
  final String query;
  final SearchResultsTab initialTab;

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen>
    with TickerProviderStateMixin {
  late SearchResultsTab _selected = widget.initialTab;
  late SearchQuery _query = SearchQuery.parse(widget.query);
  TabController? _tabController;
  List<SearchResultsTab> _tabs = const [];

  /// The "People you follow" filter of the post tabs (`search_filters`):
  /// one choice for the screen, kept while tabs change.
  bool _fromFollowing = false;

  /// Tabs the user has looked at: only those exist (and have asked anything).
  final Set<SearchResultsTab> _opened = {};

  /// One SearchPeople for the query, shared by the People tab and Top's
  /// people preview: created the first time either needs it, so neither
  /// asks twice.
  SearchResultsCubit? _people;

  /// One follow state per account, shared by the preview row and the People
  /// tab row of the same account (a follow in one shows in the other).
  final Map<String, RelationshipCubit> _follows = {};

  @override
  void didUpdateWidget(SearchResultsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      // Another query: every tab starts again.
      _query = SearchQuery.parse(widget.query);
      _opened.clear();
      _selected = widget.initialTab;
      _closeShared();
    } else if (oldWidget.initialTab != widget.initialTab) {
      _selected = widget.initialTab;
    }
  }

  void _syncTabController(
    List<SearchResultsTab> tabs,
    SearchResultsTab selected,
  ) {
    final same =
        _tabController != null &&
        _tabs.length == tabs.length &&
        [for (var i = 0; i < tabs.length; i++) _tabs[i] == tabs[i]]
            .every((e) => e);
    final idx = tabs.indexOf(selected).clamp(0, tabs.length - 1);
    if (!same) {
      _tabs = tabs;
      _tabController
        ?..removeListener(_onTabControllerChanged)
        ..dispose();
      _tabController = TabController(
        length: tabs.length,
        vsync: this,
        initialIndex: idx,
      )..addListener(_onTabControllerChanged);
      return;
    }
    if (_tabController != null &&
        !_tabController!.indexIsChanging &&
        _tabController!.index != idx) {
      _tabController!.animateTo(
        idx,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : null,
      );
    }
  }

  void _onTabControllerChanged() {
    final controller = _tabController;
    if (controller == null || controller.indexIsChanging) return;
    final idx = controller.index;
    if (idx < 0 || idx >= _tabs.length) return;
    final next = _tabs[idx];
    if (next != _selected) {
      _select(next);
    }
  }

  @override
  void dispose() {
    _tabController
      ?..removeListener(_onTabControllerChanged)
      ..dispose();
    _closeShared();
    super.dispose();
  }

  void _closeShared() {
    unawaited(_people?.close());
    _people = null;
    for (final cubit in _follows.values) {
      unawaited(cubit.close());
    }
    _follows.clear();
  }

  SearchResultsCubit _peopleCubit() => _people ??= SearchResultsCubit(
    repository: context.read<SearchRepository>(),
    tab: SearchResultsTab.people,
    query: _query,
    onUnexpectedError: context.read<UnexpectedErrorReporter>(),
  )..load();

  /// The Follow control of [item]'s rows, over the shared follow state.
  Widget _follow(graph.UserListItem item) {
    final userId = item.user.userId;
    final cubit = _follows[userId] ??= RelationshipCubit(
      graphRepository: context.read<GraphRepository>(),
      userId: userId,
      initial: graph.Relationship(
        userId: userId,
        followState: item.relationship.followState,
        blocking: item.relationship.blocking,
        muting: item.relationship.muting,
      ),
    );
    return BlocProvider.value(
      value: cubit,
      child: const FollowButton(source: FollowSource.search),
    );
  }

  /// Back to where the user came from; with no history (a deep link) Home.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  void _select(SearchResultsTab tab) => setState(() => _selected = tab);

  void _setFromFollowing(bool value) => setState(() => _fromFollowing = value);

  @override
  Widget build(BuildContext context) {
    final searchLists = isFeatureEnabled(context, kFeatureSearchLists);
    final plansOn = isFeatureEnabled(context, kFeatureBeacons);
    final listsOn = searchLists && isFeatureEnabled(context, kFeatureLists);
    final communitiesOn =
        searchLists && isFeatureEnabled(context, kFeatureCommunities);
    final followsOn = isFeatureEnabled(context, kFeatureListFollows);
    final filtersOn = isFeatureEnabled(context, kFeatureSearchFilters);
    // A tab whose flag is off is not offered; a link to it opens Top.
    final tabs = [
      for (final tab in SearchResultsTab.values)
        if (switch (tab) {
          SearchResultsTab.plans => plansOn,
          SearchResultsTab.lists => listsOn,
          SearchResultsTab.communities => communitiesOn,
          _ => true,
        })
          tab,
    ];
    final selected = tabs.contains(_selected)
        ? _selected
        : SearchResultsTab.top;
    _syncTabController(tabs, selected);
    _opened.add(selected);
    // Top previews people only for a query People can search (never a
    // #tag): no SearchPeople is spent otherwise.
    final previewPeople =
        _opened.contains(SearchResultsTab.top) && _query.canSearchPeople;
    final people = previewPeople || _opened.contains(SearchResultsTab.people)
        ? _peopleCubit()
        : null;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final theme = Theme.of(context);
    final searchField = AppSearchField(
      key: ValueKey(widget.query),
      initialText: widget.query,
      phoneResults: phone,
      onSubmitted: (context, canonical) =>
          context.pushReplacement(searchResultsLocation(canonical)),
    );
    return Scaffold(
      backgroundColor: phone && theme.brightness == Brightness.light
          ? AppThread.canvas
          : null,
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          showVerticalBorders: !phone,
          child: Column(
            children: [
              if (phone)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: _back,
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(44),
                            minimumSize: const Size.square(44),
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: DzIcon(
                            DzIcons.back,
                            size: 22,
                            strokeWidth: 2,
                            color: theme.brightness == Brightness.light
                                ? AppPostDetail.inkLight
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: searchField),
                      ],
                    ),
                  ),
                )
              else
                AppBackHeader(
                  title: 'Search',
                  onBack: _back,
                  titleContent: searchField,
                ),
              AppTabBar(
                style: AppTabBarStyle.zSearch,
                controller: _tabController,
                semanticLabel: 'Search results',
                selectedIndex: tabs.indexOf(selected),
                onChanged: (index) {
                  _tabController?.animateTo(
                    index,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : null,
                  );
                  _select(tabs[index]);
                },
                tabs: [for (final tab in tabs) AppTab(label: tab.label)],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    for (final tab in tabs)
                      AppKeepAliveTabPage(
                        key: ValueKey('search-page-${tab.name}'),
                        child: _opened.contains(tab)
                            ? _ResultsTab(
                                key: ValueKey('${widget.query}|${tab.name}'),
                                tab: tab,
                                query: _query,
                                people: people,
                                previewPeople: previewPeople,
                                follow: _follow,
                                followsEnabled: followsOn,
                                fromFollowing:
                                    filtersOn &&
                                    _fromFollowing &&
                                    (phone || tab != SearchResultsTab.top),
                                showFilter: filtersOn,
                                onFilter: _setFromFollowing,
                                visible: tab == selected,
                                onSeeLatest: () =>
                                    _select(SearchResultsTab.latest),
                                onViewAllPeople: () =>
                                    _select(SearchResultsTab.people),
                              )
                            : const PostListSkeleton(rows: 4),
                      ),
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

class _ResultsTab extends StatefulWidget {
  const _ResultsTab({
    super.key,
    required this.tab,
    required this.query,
    required this.people,
    required this.previewPeople,
    required this.follow,
    required this.followsEnabled,
    required this.fromFollowing,
    required this.showFilter,
    required this.onFilter,
    required this.visible,
    required this.onSeeLatest,
    required this.onViewAllPeople,
  });

  final SearchResultsTab tab;
  final SearchQuery query;

  /// The shared people results; set whenever People or Top's preview is
  /// shown.
  final SearchResultsCubit? people;
  final bool previewPeople;
  final Widget Function(graph.UserListItem item) follow;

  /// `list_follows`: the Lists tab's Follow buttons.
  final bool followsEnabled;

  /// The screen's "People you follow" choice (already false with
  /// `search_filters` off) and whether to draw the filter row.
  final bool fromFollowing;
  final bool showFilter;
  final ValueChanged<bool> onFilter;

  /// This tab is the one in front: a changed filter is applied then, so a tab
  /// out of sight asks nothing.
  final bool visible;
  final VoidCallback onSeeLatest;
  final VoidCallback onViewAllPeople;

  @override
  State<_ResultsTab> createState() => _ResultsTabState();
}

class _ResultsTabState extends State<_ResultsTab> {
  SearchResultsCubit? _posts;

  bool get _ownsPosts =>
      widget.tab != SearchResultsTab.plans &&
      widget.tab != SearchResultsTab.lists &&
      widget.tab != SearchResultsTab.communities &&
      !(widget.tab == SearchResultsTab.people && widget.people != null);

  @override
  void initState() {
    super.initState();
    if (_ownsPosts) {
      GraphRepository? graph;
      try {
        graph = context.read<GraphRepository>();
      } on ProviderNotFoundException {
        graph = null;
      }
      PostsRepository? posts;
      try {
        posts = context.read<PostsRepository>();
      } on ProviderNotFoundException {
        posts = null;
      }
      Stream<String>? removedPosts;
      try {
        removedPosts = posts?.removedPosts;
      } on Object {
        removedPosts = null;
      }
      _posts = SearchResultsCubit(
        repository: context.read<SearchRepository>(),
        tab: widget.tab,
        query: widget.query,
        fromFollowing: widget.fromFollowing,
        removedPosts: removedPosts,
        relationshipChanges: graph == null
            ? null
            : relationshipChangesOf(graph),
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
      )..load();
    }
  }

  @override
  void didUpdateWidget(_ResultsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final posts = _posts;
    if (posts != null && widget.visible) {
      unawaited(posts.setFromFollowing(widget.fromFollowing));
    }
  }

  @override
  void dispose() {
    unawaited(_posts?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final people = widget.people;
    final tab = widget.tab;
    if (tab == SearchResultsTab.plans) {
      return PlanSearchResults(query: widget.query.body);
    }
    if (tab == SearchResultsTab.lists) {
      return SearchListsBody(
        query: widget.query.directoryQuery,
        followsEnabled: widget.followsEnabled,
      );
    }
    if (tab == SearchResultsTab.communities) {
      return SearchCommunitiesBody(query: widget.query.directoryQuery);
    }
    if (tab == SearchResultsTab.people && people != null) {
      return BlocProvider<SearchResultsCubit>.value(
        value: people,
        child: _PeopleBody(follow: widget.follow),
      );
    }
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final filter = phone
        ? SearchResultsPhoneFilters(
            followingEnabled: widget.showFilter,
            fromFollowing: widget.fromFollowing,
            onChanged: widget.onFilter,
          )
        : widget.showFilter &&
              (tab == SearchResultsTab.latest || tab == SearchResultsTab.media)
        ? SearchFollowingFilter(
            fromFollowing: widget.fromFollowing,
            onChanged: widget.onFilter,
          )
        : null;
    final preview =
        tab == SearchResultsTab.top && widget.previewPeople && people != null
        ? _PeoplePreview(
            people: people,
            follow: widget.follow,
            onViewAll: widget.onViewAllPeople,
          )
        : null;
    return BlocProvider<SearchResultsCubit>.value(
      value: _posts!,
      child: _PostsBody(
        tab: tab,
        query: widget.query,
        onSeeLatest: widget.onSeeLatest,
        peoplePreview: tab == SearchResultsTab.top && widget.previewPeople
            ? people
            : null,
        header: filter == null
            ? preview
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [filter, ?preview],
              ),
      ),
    );
  }
}

/// Top's "People" section (SearchResults mocks): the first
/// [kSearchPeoplePreviewRows] of the shared people results and "View all",
/// which opens People. Nothing while they load, when there are none or when
/// the call failed: the posts are never held up, and People shows the state.
class _PeoplePreview extends StatelessWidget {
  const _PeoplePreview({
    required this.people,
    required this.follow,
    required this.onViewAll,
  });

  final SearchResultsCubit people;
  final Widget Function(graph.UserListItem item) follow;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final graphOn = isFeatureEnabled(context, kFeatureGraph);
    final theme = Theme.of(context);
    return BlocBuilder<SearchResultsCubit, SearchResultsState>(
      bloc: people,
      builder: (context, state) {
        if (state.status != SearchResultsStatus.ready || state.people.isEmpty) {
          return const SizedBox.shrink();
        }
        if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
          return SearchResultsPhonePeople(
            people: state.people.take(kSearchPeoplePreviewRows),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.smd,
                AppSpacing.xs,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('People', style: theme.textTheme.titleLarge),
                    ),
                  ),
                  Semantics(
                    label: 'View all people',
                    button: true,
                    excludeSemantics: true,
                    onTap: onViewAll,
                    child: TextButton(
                      onPressed: onViewAll,
                      child: const Text('View all'),
                    ),
                  ),
                ],
              ),
            ),
            for (final item in state.people.take(kSearchPeoplePreviewRows))
              UserListRow(
                key: ValueKey('search-preview-${item.user.userId}'),
                item: item,
                followSource: FollowSource.search,
                showDivider: false,
                trailing: graphOn ? follow(item) : const SizedBox.shrink(),
              ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
          ],
        );
      },
    );
  }
}

/// The empty state for "nothing to show": words for a [SearchResultsNote], or
/// "No results for ...".
Widget _noteView(SearchResultsNote note, {required String emptyTitle}) {
  return switch (note) {
    SearchResultsNote.unsupported => const AppEmptyView(
      icon: Icons.tag,
      title: kSearchPostsHintTitle,
      subtitle: kSearchPostsHintBody,
    ),
    SearchResultsNote.peopleTooShort => const AppEmptyView(
      icon: Icons.person_search_outlined,
      title: kSearchPeopleTooShortTitle,
      subtitle: kSearchPeopleTooShortBody,
    ),
    SearchResultsNote.invalid => const AppEmptyView(
      icon: Icons.search_off,
      title: kSearchInvalidTitle,
      subtitle: kSearchInvalidBody,
    ),
    SearchResultsNote.none => AppEmptyView(
      icon: Icons.search_off,
      title: emptyTitle,
      subtitle: 'Try another search.',
    ),
  };
}

String _noticeMessage(AppException error) => switch (error) {
  RateLimitedException() => rateLimitedMessage(error),
  NetworkException() => "You're offline. Showing what was found.",
  _ => "Couldn't refresh the results.",
};

class _PostsBody extends StatelessWidget {
  const _PostsBody({
    required this.tab,
    required this.query,
    required this.onSeeLatest,
    this.header,
    this.peoplePreview,
  });

  final SearchResultsTab tab;
  final SearchQuery query;
  final VoidCallback onSeeLatest;

  /// Top's people preview, above the posts (and above their empty state).
  final Widget? header;
  final SearchResultsCubit? peoplePreview;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SearchResultsCubit>();
    return BlocBuilder<SearchResultsCubit, SearchResultsState>(
      builder: (context, state) {
        final error = state.error;
        // A rate limit on page 1 keeps its Retry (the shared error view has
        // none for it).
        if (state.status == SearchResultsStatus.error &&
            error is RateLimitedException) {
          final view = SearchRateLimitedView(error: error, onRetry: cubit.load);
          // The filter row stays, so it can still be turned off.
          return header == null
              ? view
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header!,
                    Expanded(child: SingleChildScrollView(child: view)),
                  ],
                );
        }
        // Pull to refresh asks for the posts only: the preview keeps its
        // rows (People's own refresh asks SearchPeople again).
        final emptyTitle = 'No results for "${query.canonical}"';
        final isTop = tab == SearchResultsTab.top;
        final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
        final compact = phone && tab != SearchResultsTab.media;
        final match = RegExp(
          query.isValid && query.body.isNotEmpty
              ? RegExp.escape(query.canonical)
              : r'(?!)',
          caseSensitive: false,
          unicode: true,
        );
        final empty = _noteView(state.note, emptyTitle: emptyTitle);
        final preview = peoplePreview;
        return HistoryPostList(
          rows: state.posts,
          loading:
              state.status == SearchResultsStatus.loading ||
              state.status == SearchResultsStatus.idle,
          loadingMore: state.status == SearchResultsStatus.loadingMore,
          hasMore: state.hasMore,
          error: state.status == SearchResultsStatus.error ? error : null,
          notice: state.notice,
          noticeFromPaging: cubit.noticeFromPaging,
          rowKeyPrefix: 'search-${tab.name}',
          // Search never returns withheld rows; this is the inert fallback.
          withheldAction: WithheldAction.unlike,
          loadingLabel: 'Loading results',
          noticeMessage: _noticeMessage,
          empty: preview == null || state.note != SearchResultsNote.none
              ? empty
              : BlocBuilder<SearchResultsCubit, SearchResultsState>(
                  bloc: preview,
                  builder: (context, peopleState) => peopleState.people.isEmpty
                      ? empty
                      : const SizedBox.shrink(),
                ),
          unavailable: searchUnavailableView,
          header: header,
          resultRow: compact
              ? (view, onOpen) => SearchResultsPhonePost(
                  view: view,
                  onOpen: onOpen,
                  match: match,
                )
              : null,
          endNote: isTop && !phone && state.posts.isNotEmpty
              ? _SeeLatest(onPressed: onSeeLatest)
              : null,
          onRefresh: cubit.refresh,
          onLoadMore: () => unawaited(cubit.loadMore()),
          onShowMore: state.pagingPaused
              ? () => unawaited(cubit.showMore())
              : null,
          onReload: cubit.load,
          onRetryNotice: cubit.retry,
        );
      },
    );
  }
}

/// The footer of Top: a text button to the Latest tab (48dp target).
class _SeeLatest extends StatelessWidget {
  const _SeeLatest({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Center(
        child: TextButton(
          onPressed: onPressed,
          child: const Text(kSeeLatestLabel),
        ),
      ),
    );
  }
}

class _PeopleBody extends StatefulWidget {
  const _PeopleBody({required this.follow});

  final Widget Function(graph.UserListItem item) follow;

  @override
  State<_PeopleBody> createState() => _PeopleBodyState();
}

class _PeopleBodyState extends State<_PeopleBody> {
  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SearchResultsCubit>();
    final graphOn = isFeatureEnabled(context, kFeatureGraph);
    return BlocBuilder<SearchResultsCubit, SearchResultsState>(
      builder: (context, state) {
        return RefreshIndicator(
          onRefresh: cubit.refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              ..._slivers(context, cubit, state, graphOn),
              const ShellBottomInsetSliver(),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _slivers(
    BuildContext context,
    SearchResultsCubit cubit,
    SearchResultsState state,
    bool graphOn,
  ) {
    final notice = state.notice;
    if (state.status == SearchResultsStatus.loading ||
        state.status == SearchResultsStatus.idle) {
      return const [
        SliverToBoxAdapter(
          child: UserListSkeleton(semanticsLabel: 'Loading people'),
        ),
      ];
    }
    final error = state.error;
    if (state.status == SearchResultsStatus.error && error != null) {
      return [
        SliverToBoxAdapter(
          child: switch (error) {
            FeatureDisabledException() => searchUnavailableView,
            final RateLimitedException e => SearchRateLimitedView(
              error: e,
              onRetry: cubit.load,
            ),
            _ => AppErrorView(error: error, onRetry: cubit.load),
          },
        ),
      ];
    }
    if (state.people.isEmpty) {
      final query = cubit.query;
      return [
        SliverToBoxAdapter(
          child: _noteView(
            state.note,
            emptyTitle: 'No people found for "${query.canonical}"',
          ),
        ),
      ];
    }
    return [
      if (notice != null)
        SliverToBoxAdapter(
          child: AppNoticeBanner(
            message: _noticeMessage(notice),
            onRetry: noticeCanRetry(notice) ? cubit.retry : null,
          ),
        ),
      SliverList.builder(
        itemCount: state.people.length,
        itemBuilder: (context, index) {
          final item = state.people[index];
          return UserListRow(
            key: ValueKey('search-person-${item.user.userId}'),
            item: item,
            followSource: FollowSource.search,
            // The follow state the preview shares; without the graph flag
            // there is no Follow control to offer.
            trailing: graphOn ? widget.follow(item) : const SizedBox.shrink(),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
    ];
  }
}
