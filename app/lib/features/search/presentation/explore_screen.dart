import 'dart:async';
import 'dart:math' as math;
import 'dart:math' show Random;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/app_top_bar.dart';
import '../../../core/widgets/shell/explore_retap_signal.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/layout/nested_refresh.dart';
import '../../../shared/widgets/primitives/layout/nested_tab_page.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/nearby_plans_cubit.dart';

import '../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../posts/data/posts_repository.dart' show PostsRepository;
import '../../graph/presentation/graph_feature_flags.dart';
import '../../location/data/location_repository.dart';
import '../../location/domain/location_feature_flag.dart';
import '../domain/explore_feed.dart';
import '../domain/explore_tab.dart';
import 'bloc/explore_feed_cubit.dart';
import 'explore_feed_viewer_screen.dart';
import 'widgets/explore/explore_feed_grid.dart';
import 'widgets/explore/explore_people_section.dart';
import 'widgets/explore/explore_nearby_section.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../domain/search_feature_flags.dart';
import 'bloc/trends_cubit.dart';
import 'widgets/explore/explore_trends_section.dart';
import 'widgets/search/app_search_field.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';

/// The height reserved for the search field in Explore's header at text scale
/// [scaler]: the 48dp target, or the text line plus the field's padding when the
/// text is scaled up. A pinned sliver header needs its extent up front.
double searchFieldHeightFor(TextScaler scaler) {
  final padded =
      scaler.scale(AppSpacing.lg + AppSpacing.xs) + 2 * AppSpacing.smd;
  return padded < AppSpacing.minTapTarget ? AppSpacing.minTapTarget : padded;
}

/// The Explore root: two tabs at every width, For you (Nearby preview,
/// trends, people) and Explore (the composed feed's grid), opening on
/// Explore. A link selects the tab or opens the full Nearby list.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    this.initialTab,
    this.openNearby = false,
    this.newAutoplaySeed,
  });

  /// The tab to open on (a link's `?tab=`); null keeps the open tab, or
  /// Explore on first open.
  final ExploreTab? initialTab;

  /// Opens the full nearby list from a direct link.
  final bool openNearby;

  /// Draws the seed of this visit to Explore, which picks the grid clips
  /// that autoplay (a random one by default; tests pass their own).
  final int Function()? newAutoplaySeed;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with TickerProviderStateMixin {
  /// Shared by the For you preview and the dedicated Nearby link.
  NearbyPlansCubit? _nearby;
  StreamSubscription<NearbyPlansState>? _nearbySub;
  bool _nearbyOff = false;

  /// The Explore tab's feed: made once, the first time the tab is shown, and
  /// kept across tab switches (null without an [ExploreFeedRepository]).
  ExploreFeedCubit? _feed;
  bool _feedMade = false;
  bool _feedStarted = false;

  late ExploreTab _tab = widget.initialTab ?? ExploreTab.explore;

  /// This visit's seed for which grid clips autoplay: drawn once, kept
  /// across scrolls, refreshes and tab switches.
  late final int _autoplaySeed = (widget.newAutoplaySeed ?? _drawSeed)();

  static int _drawSeed() => Random().nextInt(1 << 30) + 1;
  TabController? _tabController;
  List<ExploreTab> _tabList = const [];
  final FocusNode _searchFocusNode = FocusNode();

  /// The header's scroll (the tabs' `NestedScrollView`): a re-tap of Explore
  /// returns it to the top together with the grid.
  final ScrollController _headerScroll = ScrollController();
  bool _searchFocused = false;

  @override
  void didUpdateWidget(ExploreScreen old) {
    super.didUpdateWidget(old);
    final tab = widget.initialTab;
    if (tab != null && tab != old.initialTab) _tab = tab;
  }

  NearbyPlansCubit _makeNearby() {
    Stream<Object?>? areaChanges;
    try {
      areaChanges = context.read<LocationRepository>().changes;
    } on ProviderNotFoundException {
      areaChanges = null;
    }
    GraphRepository? graph;
    try {
      graph = context.read<GraphRepository>();
    } on ProviderNotFoundException {
      graph = null;
    }
    final cubit = NearbyPlansCubit(
      repository: context.read<BeaconsRepository>(),
      areaChanges: areaChanges,
      relationshipChanges: graph == null ? null : relationshipChangesOf(graph),
    )..load();
    _nearbySub = cubit.stream.listen((s) {
      if (s.load == NearbyLoad.disabled && mounted && !_nearbyOff) {
        setState(() => _nearbyOff = true);
      }
    });
    return cubit;
  }

  /// The feed, made on first call; null when no repository is provided.
  ExploreFeedCubit? _ensureFeed() {
    if (_feedMade) return _feed;
    _feedMade = true;
    try {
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
      _feed = ExploreFeedCubit(
        repository: context.read<ExploreFeedRepository>(),
        relationshipChanges: graph == null
            ? null
            : relationshipChangesOf(graph),
        removedPosts: removedPosts,
      );
    } on ProviderNotFoundException {
      _feed = null;
    }
    return _feed;
  }

  /// Starts the feed after this frame (its first emit must not land in a
  /// build), once.
  void _startFeed(ExploreFeedCubit feed) {
    if (_feedStarted) return;
    _feedStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) feed.start();
    });
  }

  void _syncTabController(List<ExploreTab> tabs, ExploreTab activeTab) {
    final same =
        _tabController != null &&
        _tabList.length == tabs.length &&
        [for (var i = 0; i < tabs.length; i++) _tabList[i] == tabs[i]]
            .every((e) => e);
    final activeIdx = tabs.indexOf(activeTab).clamp(0, tabs.length - 1);
    if (!same) {
      _tabList = tabs;
      _tabController
        ?..removeListener(_onTabControllerChanged)
        ..dispose();
      _tabController = TabController(
        length: tabs.length,
        vsync: this,
        initialIndex: activeIdx,
      )..addListener(_onTabControllerChanged);
      return;
    }
    if (_tabController != null &&
        !_tabController!.indexIsChanging &&
        _tabController!.index != activeIdx) {
      _tabController!.animateTo(
        activeIdx,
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
    if (idx < 0 || idx >= _tabList.length) return;
    final next = _tabList[idx];
    if (next != _tab) {
      setState(() => _tab = next);
    }
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _headerScroll.dispose();
    _tabController
      ?..removeListener(_onTabControllerChanged)
      ..dispose();
    _feed?.close();
    _nearbySub?.cancel();
    _nearby?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final trends = isFeatureEnabled(context, kFeatureTrends);
    final nearbyAvailable =
        !_nearbyOff &&
        isFeatureEnabled(context, kFeatureLocation) &&
        isFeatureEnabled(context, kFeatureBeacons);
    final nearbyLink = widget.openNearby && nearbyAvailable;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    const tabs = ExploreTab.values;
    final tab = resolveExploreTab(_tab, tabs);
    final nearby = nearbyAvailable ? _nearby ??= _makeNearby() : null;
    // Made and started the first time the Explore tab is shown.
    final feed = !nearbyLink && (tab == ExploreTab.explore || _feedMade)
        ? _ensureFeed()
        : null;
    if (feed != null && tab == ExploreTab.explore) _startFeed(feed);
    final locationOn = isFeatureEnabled(context, kFeatureLocation);
    void openSettings() => context.push(
      locationOn ? AppRouter.exploreSettingsPath : AppRouter.settingsPath,
    );
    final actions = [
      AppRoundAction(
        key: const ValueKey('explore-settings-action'),
        icon: DzIcons.sliders,
        tooltip: 'Explore settings',
        onPressed: openSettings,
      ),
    ];
    // The Search variant of the primary header: the 44 dp pill, drawn in a
    // box of at least 48 dp (its touch target and semantic bounds).
    final searchHeight = math.max(
      AppHeaderTokens.searchHeight,
      scaler.scale(AppHeaderTokens.searchFont) * 1.2 + 16,
    );
    final searchTarget = math.max(kMinInteractiveDimension, searchHeight);
    final searchField = SizedBox(
      height: searchTarget,
      child: AppSearchField(
        hintText: 'Search Dzeroth',
        phoneExplore: true,
        focusNode: _searchFocusNode,
        touchPadding: (searchTarget - searchHeight) / 2,
        onFocusChanged: (focused) {
          if (_searchFocused != focused && mounted) {
            setState(() => _searchFocused = focused);
          }
        },
      ),
    );
    final collapseChrome = phone && _searchFocused;
    final headerActions = collapseChrome
        ? [
            TextButton(
              key: const ValueKey('explore-search-cancel'),
              onPressed: _searchFocusNode.unfocus,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              child: const Text('Cancel'),
            ),
          ]
        : actions;
    final topBar = AppTopBar.sliver(
      style: AppTopBarStyle.primary,
      titleWidget: searchField,
      titleWidgetHeight: searchHeight,
      showAccountAvatar: !collapseChrome,
      actions: headerActions,
    );
    final cacheExtent = scrollCacheExtentFor(context);
    if (nearbyLink && nearby != null) {
      return Scaffold(
        body: _ClosesSuggestionsOnScroll(
          child: RefreshIndicator(
            onRefresh: nearby.load,
            child: ScrollPrefetchListener(
              enabled: nearby.state.hasMore && !nearby.state.loadingMore,
              onPrefetch: () => unawaited(nearby.loadMore()),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                scrollCacheExtent: cacheExtent,
                slivers: [
                  topBar,
                  ExploreNearbySection(cubit: nearby),
                  const ShellBottomInsetSliver(),
                ],
              ),
            ),
          ),
        ),
      );
    }
    _syncTabController(tabs, tab);
    final tabController = _tabController!;
    final tabBar = AppTabBar(
      tabs: [for (final t in tabs) AppTab(label: t.label)],
      selectedIndex: tabs.indexOf(tab),
      controller: tabController,
      onChanged: (i) {
        tabController.animateTo(
          i,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : null,
        );
        setState(() => _tab = tabs[i]);
      },
      style: AppTabBarStyle.primary,
      semanticLabel: 'Explore',
    );
    final header = [
      if (phone)
        // The tabs float and snap with the header.
        AppTopBar.sliver(
          style: AppTopBarStyle.primary,
          titleWidget: searchField,
          titleWidgetHeight: searchHeight,
          showAccountAvatar: !collapseChrome,
          actions: headerActions,
          bottom: tabBar,
          bottomHeight: AppTabBar.heightFor(
            context,
            style: AppTabBarStyle.primary,
          ),
        )
      else ...[
        AppTopBar.sliver(
          style: AppTopBarStyle.primary,
          titleWidget: searchField,
          titleWidgetHeight: searchHeight,
          showAccountAvatar: !collapseChrome,
          actions: headerActions,
          divider: false,
        ),
        AppPinnedTabBarSliver(style: AppTabBarStyle.primary, child: tabBar),
      ],
    ];
    // Pulling down refreshes the page on screen: For you's Nearby plans,
    // trends and people to follow, or the Explore feed.
    final peopleOn = isFollowSuggestionsEnabled(context);
    // Inline below desktop; from 1200 dp the shell's side column carries the
    // same suggestions ("You might like"), so one list, one place, one call.
    final peopleInline =
        peopleOn && MediaQuery.sizeOf(context).width < AppBreakpoints.desktop;
    Future<void> refreshForYou() => Future.wait([
      if (nearby != null) nearby.load(),
      if (trends) context.read<TrendsCubit>().ensureLoaded(force: true),
      if (peopleOn) ExplorePeopleSection.reload(context),
    ]);
    Widget buildPageFor(ExploreTab pageTab) {
      switch (pageTab) {
        case ExploreTab.forYou:
          return NestedRefreshTarget(
            active: pageTab == tab,
            onRefresh: refreshForYou,
            child: CustomScrollView(
              key: const PageStorageKey('explore-for-you'),
              scrollCacheExtent: cacheExtent,
              slivers: [
                if (nearby != null)
                  ExploreNearbySection(cubit: nearby, preview: true),
                if (trends) const ExploreTrendsSection(),
                if (peopleInline) const ExplorePeopleSection(forYou: true),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
                const ShellBottomInsetSliver(),
              ],
            ),
          );
        case ExploreTab.explore:
          return NestedRefreshTarget(
            active: pageTab == tab,
            onRefresh: () => feed?.refresh() ?? Future<void>.value(),
            child: ScrollPrefetchListener(
              enabled: feed != null,
              onPrefetch: () {
                if (feed != null) unawaited(feed.loadMore());
              },
              child: CustomScrollView(
                key: const PageStorageKey('explore-feed'),
                scrollCacheExtent: cacheExtent,
                slivers: [
                  if (feed != null)
                    ExploreFeedBody(
                      cubit: feed,
                      autoplaySeed: _autoplaySeed,
                      // The viewer shares this feed: back finds the grid as it
                      // was, and the viewer never closes it.
                      onOpenEntry: (i) => unawaited(
                        context.push(
                          AppRouter.exploreViewerPath,
                          extra: ExploreFeedViewerArgs(
                            cubit: feed,
                            initialIndex: i,
                          ),
                        ),
                      ),
                      active: pageTab == tab,
                      retapSignal: context.read<ExploreRetapSignal?>(),
                      outerController: _headerScroll,
                    )
                  else
                    const SliverToBoxAdapter(child: SizedBox.shrink()),
                  const ShellBottomInsetSliver(),
                ],
              ),
            ),
          );
      }
    }

    return Scaffold(
      body: _ClosesSuggestionsOnScroll(
        // A page's own indicator never sees the nested scroll's overscroll.
        child: NestedRefresh(
          child: NestedScrollView(
            controller: _headerScroll,
            floatHeaderSlivers: true,
            headerSliverBuilder: (context, _) => header,
            body: TabBarView(
              controller: tabController,
              children: [
                for (final (i, t) in tabs.indexed)
                  NestedTabPage(
                    key: ValueKey(t),
                    tabs: tabController,
                    index: i,
                    child: buildPageFor(t),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A drag on the page closes the search suggestions: the floating bar that
/// carries the field slides away with the scroll, and its overlay (anchored
/// to the field) must not stay behind. Unfocusing the field hides it.
class _ClosesSuggestionsOnScroll extends StatelessWidget {
  const _ClosesSuggestionsOnScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (n) {
        if (n.dragDetails != null && n.metrics.axis == Axis.vertical) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
        return false;
      },
      child: child,
    );
  }
}
