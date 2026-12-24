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
import '../../../core/widgets/shell/context_pane_slots.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../shared/widgets/post/card/post_card.dart' show PostHighlight;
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
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/beacons_cubit.dart';
import '../../beacons/presentation/bloc/beacons_state.dart';
import 'widgets/search/plan_search_results.dart';
import '../data/search_repository.dart';
import '../domain/search_feature_flags.dart';
import '../domain/search_filters.dart';
import '../domain/search_query.dart';
import '../domain/search_results_tab.dart';
import '../domain/search_routes.dart';
import 'bloc/search_results_cubit.dart';
import 'bloc/search_results_state.dart';
import 'widgets/search/app_search_field.dart';
import 'widgets/search/search_directory_tabs.dart';
import 'widgets/search/search_filter_views.dart';
import 'widgets/search/search_top_plans.dart';
import 'widgets/explore/explore_phone_type.dart';
import 'widgets/search/search_status_views.dart';

export 'widgets/search/search_status_views.dart'
    show kSearchUnavailableTitle, kSearchUnavailableBody;
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../shared/widgets/primitives/buttons/app_back_button.dart';

/// Copy of the results screen (our own wording).
const kSearchPostsHintTitle = 'Search posts by #hashtag';
const kSearchPostsHintBody =
    'Search for words is not available yet. Try a hashtag like #name for '
    'posts, or a handle like @name for people.';
const kSearchPeopleTooShortTitle = 'Type at least 2 characters';
const kSearchPeopleTooShortBody = 'People are found by the start of a handle.';
const kSearchInvalidTitle = "That search isn't valid";
const kSearchInvalidBody = 'Try a handle like @name or a hashtag like #name.';

/// Rows of Top's people preview (the mocks show two or three).
const kSearchPeoplePreviewRows = 3;

/// `/search?q=<query>&tab=<SearchResultsTab>`: the results of one query.
/// Display only: every tab owns a [SearchResultsCubit].
///
/// - **Tabs.** Top, Plans, People, Posts, Communities and Lists in an
///   [AppTabBar]; the default is Top, or People for an `@handle` query
///   (`SearchResultsTab.fromQuery`). A tab asks the server the first time it
///   is selected and then keeps its rows and scroll position while another is
///   in front (session memory, nothing persisted).
/// - **Top** has the best few plans and people with a way to them all, then
///   posts. Each section is left out while it has nothing.
/// - **Posts** use [HistoryPostList] for refresh, errors and paging, newest
///   first, with what matched marked. "Photos and videos" narrows them to
///   media (a request of its own); the other filters stand beside the page
///   where the shell has a side column.
/// - **People** are [UserListRow]s (Follow with the `graph` flag), one page.
/// - **Words instead of a call** for a query that cannot be searched: "Search
///   posts by #hashtag" for posts, "Type at least 2 characters" on People for
///   a one-letter query.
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

  /// What the posts are narrowed to: one choice for the screen, kept while
  /// tabs change. The side column reads it too.
  final ValueNotifier<SearchFilters> _filters = ValueNotifier(
    const SearchFilters(),
  );

  /// Whether [_filters] apply to the tab in front, so the card shows.
  final ValueNotifier<bool> _filtersApply = ValueNotifier(false);
  final ContextPaneLease _filterLease = ContextPaneLease();

  /// What is marked in the posts.
  late RegExp _match = _matchOf(_query);

  /// The public plans, shared by the Plans tab and Top.
  BeaconsCubit? _plans;

  /// Tabs the user has looked at: only those exist (and have asked anything).
  final Set<SearchResultsTab> _opened = {};

  /// One SearchPeople for the query, shared by the People tab and Top's
  /// people preview: created the first time either needs it, so neither
  /// asks twice.
  SearchResultsCubit? _people;

  /// One follow state per account, shared by the preview row and the People
  /// tab row of the same account (a follow in one shows in the other).
  final Map<String, RelationshipCubit> _follows = {};

  /// The word itself, as text and as a tag; nothing for what is no search.
  static RegExp _matchOf(SearchQuery query) => RegExp(
    query.isValid && query.body.isNotEmpty
        ? '#?${RegExp.escape(query.body)}'
        : '(?!)',
    caseSensitive: false,
    unicode: true,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final following = featureEnabledSnapshot(context, kFeatureSearchFilters);
    _filterLease.attach(
      context,
      AppRouter.searchRoute,
      (_) => ListenableBuilder(
        listenable: Listenable.merge([_filters, _filtersApply]),
        builder: (context, _) => _filtersApply.value
            ? SearchFiltersCard(
                filters: _filters.value,
                followingEnabled: following,
                onChanged: _setFilters,
              )
            : const SizedBox.shrink(),
      ),
    );
  }

  @override
  void didUpdateWidget(SearchResultsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      // Another query: every tab starts again.
      _query = SearchQuery.parse(widget.query);
      _match = _matchOf(_query);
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
    if (next != _selected.onBar) {
      _select(next);
    }
  }

  @override
  void dispose() {
    _tabController
      ?..removeListener(_onTabControllerChanged)
      ..dispose();
    _closeShared();
    unawaited(_plans?.close());
    _filterLease.dispose();
    _filters.dispose();
    _filtersApply.dispose();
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

  BeaconsCubit _plansCubit() {
    final existing = _plans;
    if (existing != null) return existing;
    final graph = context.read<GraphRepository?>();
    return _plans = BeaconsCubit(
      repository: context.read<BeaconsRepository>(),
      relationshipChanges: graph == null ? null : relationshipChangesOf(graph),
    )..load();
  }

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

  void _setFilters(SearchFilters value) =>
      setState(() => _filters.value = value);

  /// All posts and those with media, each kept once it was looked at.
  Widget _posts(
    SearchResultsTab selected,
    Widget Function(SearchResultsTab tab) resultsOf,
  ) {
    const kinds = [SearchResultsTab.latest, SearchResultsTab.media];
    if (!kinds.any(_opened.contains)) return const PostListSkeleton(rows: 4);
    final shown = selected.onBar == SearchResultsTab.latest
        ? selected
        : kinds.lastWhere(_opened.contains);
    return IndexedStack(
      index: kinds.indexOf(shown),
      children: [
        for (final kind in kinds)
          _opened.contains(kind)
              ? TickerMode(enabled: kind == shown, child: resultsOf(kind))
              : const SizedBox.shrink(),
      ],
    );
  }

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
          SearchResultsTab.media => false,
          SearchResultsTab.plans => plansOn,
          SearchResultsTab.lists => listsOn,
          SearchResultsTab.communities => communitiesOn,
          _ => true,
        })
          tab,
    ];
    final selected = tabs.contains(_selected.onBar)
        ? _selected
        : SearchResultsTab.top;
    _syncTabController(tabs, selected.onBar);
    _opened.add(selected);
    final plans =
        plansOn &&
            (selected == SearchResultsTab.plans ||
                (selected == SearchResultsTab.top &&
                    _query.isValid &&
                    _query.kind != SearchQueryKind.handle))
        ? _plansCubit()
        : _plans;
    // The side column has the filters where there is one; Top has none
    // elsewhere.
    final filtersBeside = shellSideColumnBeside(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _filtersApply.value =
          selected == SearchResultsTab.top ||
          selected.onBar == SearchResultsTab.latest;
    });
    // Top previews people only for a query People can search (never a
    // #tag): no SearchPeople is spent otherwise.
    final previewPeople =
        _opened.contains(SearchResultsTab.top) && _query.canSearchPeople;
    final people = previewPeople || _opened.contains(SearchResultsTab.people)
        ? _peopleCubit()
        : null;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final theme = Theme.of(context);
    Widget resultsOf(SearchResultsTab tab) => _ResultsTab(
      key: ValueKey('${widget.query}|${tab.name}'),
      tab: tab,
      query: _query,
      people: people,
      previewPeople: previewPeople,
      plans: plans,
      follow: _follow,
      followsEnabled: followsOn,
      filters: tab == SearchResultsTab.top && !filtersBeside
          ? const SearchFilters()
          : _filters.value,
      filterRow: tab.onBar != SearchResultsTab.latest
          ? null
          : SearchFilterRow(
              media: tab == SearchResultsTab.media,
              onMedia: (media) => _select(
                media ? SearchResultsTab.media : SearchResultsTab.latest,
              ),
              filters: filtersBeside ? null : _filters.value,
              followingEnabled: filtersOn,
              onChanged: _setFilters,
            ),
      visible: tab == selected,
      onSeeAll: _select,
    );
    final searchField = AppSearchField(
      key: ValueKey(widget.query),
      initialText: widget.query,
      onSubmitted: (context, canonical) =>
          context.pushReplacement(searchResultsLocation(canonical)),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          showVerticalBorders: !phone,
          child: PostHighlight(
            pattern: _match,
            child: Column(
              children: [
                if (phone)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Row(
                        children: [
                          AppBackButton(
                            onPressed: _back,
                            icon: DzIcon(
                              DzIcons.back,
                              size: 22,
                              strokeWidth: 2,
                              color: theme.colorScheme.onSurface,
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
                  selectedIndex: tabs.indexOf(selected.onBar),
                  onChanged: (index) {
                    _tabController?.animateTo(
                      index,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : null,
                    );
                    if (tabs[index] != selected.onBar) _select(tabs[index]);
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
                          child: tab == SearchResultsTab.latest
                              ? _posts(selected, resultsOf)
                              : _opened.contains(tab)
                              ? resultsOf(tab)
                              : const PostListSkeleton(rows: 4),
                        ),
                    ],
                  ),
                ),
              ],
            ),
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
    required this.plans,
    required this.follow,
    required this.followsEnabled,
    required this.filters,
    required this.filterRow,
    required this.visible,
    required this.onSeeAll,
  });

  final SearchResultsTab tab;
  final SearchQuery query;

  /// The shared people results; set whenever People or Top's preview is
  /// shown.
  final SearchResultsCubit? people;
  final bool previewPeople;

  /// The shared public plans, where plans are on and asked for.
  final BeaconsCubit? plans;
  final Widget Function(graph.UserListItem item) follow;

  /// `list_follows`: the Lists tab's Follow buttons.
  final bool followsEnabled;

  /// What narrows the posts, and the row to change it (null: elsewhere).
  final SearchFilters filters;
  final Widget? filterRow;

  /// This tab is the one in front: a changed filter is applied then, so a tab
  /// out of sight asks nothing.
  final bool visible;
  final ValueChanged<SearchResultsTab> onSeeAll;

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
        filters: widget.filters,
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
      unawaited(posts.setFilters(widget.filters));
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
      return PlanSearchResults(query: widget.query.body, plans: widget.plans!);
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
    final top = tab == SearchResultsTab.top;
    final previews = [
      if (widget.plans case final plans? when top)
        SearchTopPlans(
          plans: plans,
          query: widget.query.body,
          onSeeAll: () => widget.onSeeAll(SearchResultsTab.plans),
        ),
      if (people != null && top && widget.previewPeople)
        _PeoplePreview(
          people: people,
          follow: widget.follow,
          onSeeAll: () => widget.onSeeAll(SearchResultsTab.people),
        ),
      ?widget.filterRow,
    ];
    return BlocProvider<SearchResultsCubit>.value(
      value: _posts!,
      child: _PostsBody(
        tab: tab,
        query: widget.query,
        onSeeLatest: () => widget.onSeeAll(SearchResultsTab.latest),
        people: top && widget.previewPeople ? people : null,
        plans: top ? widget.plans : null,
        header: previews.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: previews,
              ),
      ),
    );
  }
}

/// Top's "People": the first [kSearchPeoplePreviewRows] of the shared people
/// results and "See all", which opens People. Nothing while they load, when there are none or when
/// the call failed: the posts are never held up, and People shows the state.
class _PeoplePreview extends StatelessWidget {
  const _PeoplePreview({
    required this.people,
    required this.follow,
    required this.onSeeAll,
  });

  final SearchResultsCubit people;
  final Widget Function(graph.UserListItem item) follow;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final graphOn = isFeatureEnabled(context, kFeatureGraph);
    return BlocBuilder<SearchResultsCubit, SearchResultsState>(
      bloc: people,
      builder: (context, state) {
        if (state.status != SearchResultsStatus.ready || state.people.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExplorePhoneHeading('People', onSeeAll: onSeeAll),
            for (final item in state.people.take(kSearchPeoplePreviewRows))
              UserListRow(
                key: ValueKey('search-preview-${item.user.userId}'),
                item: item,
                followSource: FollowSource.search,
                showDivider: false,
                trailing: graphOn ? follow(item) : const SizedBox.shrink(),
              ),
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
    this.people,
    this.plans,
  });

  final SearchResultsTab tab;
  final SearchQuery query;
  final VoidCallback onSeeLatest;

  /// Above the posts and above their empty state: Top's plans and people, or
  /// the filters.
  final Widget? header;

  /// Whose rows [header] shows on Top: with any, no posts is no empty page.
  final SearchResultsCubit? people;
  final BeaconsCubit? plans;

  /// [empty], or nothing where Top has plans or people to show.
  Widget _emptyUnlessOthers(SearchResultsNote note, Widget empty) {
    final people = this.people;
    final plans = this.plans;
    if (note != SearchResultsNote.none) return empty;
    var child = empty;
    if (people != null) {
      final inner = child;
      child = BlocBuilder<SearchResultsCubit, SearchResultsState>(
        bloc: people,
        builder: (context, state) =>
            state.people.isEmpty ? inner : const SizedBox.shrink(),
      );
    }
    if (plans != null) {
      final inner = child;
      child = BlocBuilder<BeaconsCubit, BeaconsState>(
        bloc: plans,
        builder: (context, state) =>
            matchingPlans(state.views, query.body).isEmpty
            ? inner
            : const SizedBox.shrink(),
      );
    }
    return child;
  }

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
        final empty = _emptyUnlessOthers(
          state.note,
          _noteView(state.note, emptyTitle: emptyTitle),
        );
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
          empty: empty,
          unavailable: searchUnavailableView,
          header: isTop && state.posts.isNotEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?header,
                    ExplorePhoneHeading(
                      'Posts',
                      onSeeAll: onSeeLatest,
                      seeAllLabel: 'See latest',
                    ),
                  ],
                )
              : header,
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
