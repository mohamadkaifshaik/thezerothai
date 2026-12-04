import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../shared/widgets/primitives/app_tab_bar.dart';
import '../../../shared/widgets/primitives/nested_refresh.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/nearby_plans_cubit.dart';

import '../../communities/domain/communities_feature_flag.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../location/domain/location_feature_flag.dart';
import '../domain/explore_tab.dart';
import 'widgets/explore_people_section.dart';
import 'widgets/explore_nearby_section.dart';
import 'widgets/explore_phone_header.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../graph/presentation/widgets/who_to_follow_card.dart';
import '../domain/search_feature_flags.dart';
import '../../media/domain/media_feature_flag.dart';
import '../data/search_repository.dart';
import 'bloc/explore_media_cubit.dart';
import 'bloc/trends_cubit.dart';
import 'widgets/explore_media_section.dart';
import 'explore_trending_body.dart';
import 'trending_sections_model.dart';
import 'widgets/explore_trends_section.dart';
import 'widgets/app_search_field.dart';
import '../../../core/widgets/shell_bottom_inset_sliver.dart';

/// The height reserved for the search field in Explore's header at text scale
/// [scaler]: the 48dp target, or the text line plus the field's padding when the
/// text is scaled up. A pinned sliver header needs its extent up front.
double searchFieldHeightFor(TextScaler scaler) {
  final padded =
      scaler.scale(AppSpacing.lg + AppSpacing.xs) + 2 * AppSpacing.smd;
  return padded < AppSpacing.minTapTarget ? AppSpacing.minTapTarget : padded;
}

/// The Explore root, with a For you landing on phones where Nearby is
/// available. Feature flags govern destinations and deep links select tabs.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    this.initialTab,
    this.openNearby = false,
    this.initialTag,
    this.linkKey,
  });

  /// The hashtag a link's `?tag=` names (validated, no `#`): Trending opens
  /// filtered to it. Null leaves the filter as it is.
  final String? initialTag;

  /// Changes with every in-app navigation to the link (the route's `extra`),
  /// so the same `?tag=` applies again after the filter was cleared; a link
  /// with none applies when the tag itself changes.
  final Object? linkKey;

  /// The tab to open on (a link's `?tab=`); null keeps the open tab, or
  /// Trending on first open. Falls back to Trending if the tab is not offered.
  final ExploreTab? initialTab;

  /// Opens the full nearby list from a direct link.
  final bool openNearby;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with TickerProviderStateMixin {
  /// The Media section's photos, one fetch per open (null while a flag it
  /// needs is off). Shared with the Media page by its route's `extra`.
  ExploreMediaCubit? _media;

  /// The Trending tab's Posts and Media sections (the `trending_posts` and
  /// `trending_media` flags): the section shown, the hashtag filter and the
  /// cubits of both, made the first time a flag allows it and kept for the
  /// session of the screen.
  TrendingSectionsModel? _trending;

  /// Shared by the For you preview and the dedicated Nearby link.
  NearbyPlansCubit? _nearby;
  StreamSubscription<NearbyPlansState>? _nearbySub;
  bool _nearbyOff = false;
  late ExploreTab _tab = widget.initialTab ?? ExploreTab.forYou;
  TabController? _tabController;
  List<ExploreTab> _tabList = const [];
  final FocusNode _searchFocusNode = FocusNode();
  bool _searchFocused = false;

  /// A link's hashtag not yet given to the Trending model (made lazily).
  late String? _pendingTag = widget.initialTag;

  @override
  void didUpdateWidget(ExploreScreen old) {
    super.didUpdateWidget(old);
    final tab = widget.initialTab;
    if (tab != null && tab != old.initialTab) _tab = tab;
    final tag = widget.initialTag;
    if (tag != null &&
        (tag != old.initialTag ||
            (widget.linkKey != null && widget.linkKey != old.linkKey))) {
      // A link to a hashtag opens Trending with it selected.
      _tab = tab ?? ExploreTab.trending;
      final model = _trending;
      if (model != null) {
        model.openTag(tag);
      } else {
        _pendingTag = tag;
      }
    }
  }

  /// A Trending section switched itself off (FEATURE_DISABLED): the layout
  /// follows.
  void _onTrending() {
    if (mounted) setState(() {});
  }

  NearbyPlansCubit _makeNearby() {
    final cubit = NearbyPlansCubit(
      repository: context.read<BeaconsRepository>(),
    )..load();
    _nearbySub = cubit.stream.listen((s) {
      if (s.load == NearbyLoad.disabled && mounted && !_nearbyOff) {
        setState(() => _nearbyOff = true);
      }
    });
    return cubit;
  }

  bool _mediaAllowed(BuildContext context) =>
      isFeatureEnabled(context, kFeatureSearch) &&
      isFeatureEnabled(context, kFeatureMedia) &&
      isFeatureEnabled(context, kFeatureTrends);

  bool _postsAllowed(BuildContext context) =>
      isFeatureEnabled(context, kFeatureSearch) &&
      isFeatureEnabled(context, kFeatureTrendingPosts) &&
      !(_trending?.postsOff ?? false);

  bool _trendingMediaAllowed(BuildContext context) =>
      isFeatureEnabled(context, kFeatureSearch) &&
      isFeatureEnabled(context, kFeatureTrendingMedia) &&
      !(_trending?.mediaOff ?? false);

  void _syncTabController(List<ExploreTab> tabs, ExploreTab activeTab) {
    final same =
        _tabController != null &&
        _tabList.length == tabs.length &&
        [for (var i = 0; i < tabs.length; i++) _tabList[i] == tabs[i]].every(
          (e) => e,
        );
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
    if (next == ExploreTab.communities) {
      final prevIdx = _tabList.indexOf(_tab).clamp(0, _tabList.length - 1);
      controller.animateTo(prevIdx, duration: Duration.zero);
      context.push(AppRouter.communitiesPath);
      return;
    }
    if (next != _tab) {
      setState(() => _tab = next);
    }
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _tabController
      ?..removeListener(_onTabControllerChanged)
      ..dispose();
    _trending?.dispose();
    _media?.close();
    _nearbySub?.cancel();
    _nearby?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final trends = isFeatureEnabled(context, kFeatureTrends);
    // The new Trending tab (Posts and/or Media sections) or, with both of
    // those flags off, today's tab.
    final postsOn = _postsAllowed(context);
    final trendingMediaOn = _trendingMediaAllowed(context);
    final newTrending = postsOn || trendingMediaOn;
    final showMedia = !newTrending && _mediaAllowed(context);
    // Made the first time the flags allow it and kept after that, so a flag
    // flicker never asks again.
    final media = showMedia
        ? _media ??= ExploreMediaCubit(
            repository: context.read<SearchRepository>(),
          )
        : null;
    final nearbyAvailable =
        !_nearbyOff &&
        isFeatureEnabled(context, kFeatureLocation) &&
        isFeatureEnabled(context, kFeatureBeacons);
    final nearbyLink = widget.openNearby && nearbyAvailable;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final showForYou = phone && nearbyAvailable && !widget.openNearby;
    final tabs = [
      if (showForYou) ExploreTab.forYou,
      ExploreTab.trending,
      if (showForYou && postsOn) ExploreTab.latest,
      if (showForYou && trendingMediaOn) ExploreTab.media,
      if (showForYou && isFeatureEnabled(context, kFeatureCommunities))
        ExploreTab.communities,
    ];
    final tab = resolveExploreTab(_tab, tabs);
    final showBar = tabs.length > 1;
    if (showBar) {
      _syncTabController(tabs, tab);
    }
    final tabController = showBar ? _tabController : null;
    final nearby =
        nearbyLink || tabs.contains(ExploreTab.forYou)
        ? _nearby ??= _makeNearby()
        : null;
    final locationOn = isFeatureEnabled(context, kFeatureLocation);
    void openSettings() => context.push(
      locationOn ? AppRouter.exploreSettingsPath : AppRouter.settingsPath,
    );
    final actions = [
      AppTopBarAction(
        icon: Icons.settings_outlined,
        tooltip: 'Settings',
        onPressed: openSettings,
      ),
    ];
    final tabBar = showBar
        ? AppTabBar(
            tabs: [for (final t in tabs) AppTab(label: t.label)],
            selectedIndex: tabs.indexOf(tab),
            controller: tabController,
            onChanged: (i) {
              final next = tabs[i];
              if (next == ExploreTab.communities) {
                context.push(AppRouter.communitiesPath);
              } else {
                tabController?.animateTo(
                  i,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : null,
                );
                setState(() => _tab = next);
              }
            },
            autoWidth: !showForYou,
            style: AppTabBarStyle.zExplore,
            semanticLabel: 'Explore',
          )
        : null;
    final searchField = AppSearchField(
      focusNode: _searchFocusNode,
      onFocusChanged: (focused) {
        if (_searchFocused != focused && mounted) {
          setState(() => _searchFocused = focused);
        }
      },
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
    final header = [
      if (showForYou)
        ExplorePhoneHeader(tabs: tabBar!, onSettings: openSettings)
      else ...[
        AppTopBar.sliver(
          titleWidget: searchField,
          titleWidgetHeight: searchFieldHeightFor(scaler),
          showAccountAvatar: !collapseChrome,
          actions: headerActions,
        ),
        if (tabBar != null)
          AppPinnedTabBarSliver(style: AppTabBarStyle.zExplore, child: tabBar),
      ],
    ];
    if (nearbyLink && nearby != null) {
      return Scaffold(
        body: _ClosesSuggestionsOnScroll(
          child: RefreshIndicator(
            onRefresh: nearby.load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                ...header,
                ExploreNearbySection(cubit: nearby),
                const ShellBottomInsetSliver(),
              ],
            ),
          ),
        ),
      );
    }
    // In the tabbed view, pulling down refreshes the page on screen: the
    // trends, and for For you the Nearby plans and the people to follow.
    final peopleOn = isFollowSuggestionsEnabled(context);
    Future<void> refreshTrends({bool nearbyToo = false}) => Future.wait([
      if (nearbyToo && nearby != null) nearby.load(),
      if (trends) context.read<TrendsCubit>().ensureLoaded(force: true),
      if (peopleOn) ExplorePeopleSection.reload(context),
    ]);
    Widget nestedPage(ExploreTab pageTab, Widget page) => NestedRefreshTarget(
      active: pageTab == tab,
      onRefresh: () => refreshTrends(nearbyToo: pageTab == ExploreTab.forYou),
      child: page,
    );
    Widget buildPageFor(ExploreTab pageTab, {required bool includeHeader}) {
      if (pageTab == ExploreTab.communities) {
        return const SizedBox.shrink();
      }
      if (pageTab == ExploreTab.forYou) {
        final page = CustomScrollView(
          key: const PageStorageKey('explore-for-you'),
          slivers: [
            if (includeHeader) ...header,
            if (nearby != null)
              ExploreNearbySection(cubit: nearby, preview: true),
            if (trends) const ExploreTrendsSection(forYou: true),
            if (isFollowSuggestionsEnabled(context))
              const ExplorePeopleSection(forYou: true),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
            const ShellBottomInsetSliver(),
          ],
        );
        return includeHeader ? page : nestedPage(pageTab, page);
      }
      if (newTrending) {
        final model = _trending ??= TrendingSectionsModel(
          repository: context.read<SearchRepository>(),
          initialTag: _pendingTag,
        )..addListener(_onTrending);
        _pendingTag = null;
        return ExploreTrendingBody(
          key: ValueKey('explore-${pageTab.name}'),
          model: model,
          topBar: includeHeader ? header[0] : null,
          topBarBox: AppTopBar.of(
            context,
            titleWidget: searchField,
            titleWidgetHeight: searchFieldHeightFor(scaler),
            actions: actions,
          ),
          exploreTabBar: includeHeader && !showForYou ? tabBar : null,
          pinnedTopBarHeight: includeHeader && showForYou
              ? ExplorePhoneHeader.heightOf(context) +
                    MediaQuery.paddingOf(context).top
              : 0,
          trendsOn: trends,
          postsOn: postsOn && pageTab != ExploreTab.media,
          mediaOn: trendingMediaOn && pageTab != ExploreTab.latest,
          active: pageTab == tab,
        );
      }
      Widget scroll = CustomScrollView(
        key: ValueKey('explore-legacy-${pageTab.name}'),
        slivers: [
          if (includeHeader) ...header,
          if (trends) const ExploreTrendsSection(),
          if (media != null) ExploreMediaSection(cubit: media),
          // Inline below desktop; from 1200 dp the shell's side column carries
          // the same suggestions ("You might like"), so one card, one place.
          // The sliver itself stays, so the list keeps its shape across 1200.
          SliverToBoxAdapter(
            child: MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet
                ? const SizedBox.shrink()
                : const WhoToFollowCard(margin: EdgeInsets.all(AppSpacing.md)),
          ),
          const ShellBottomInsetSliver(),
        ],
      );
      if (media != null) {
        scroll = ExploreMediaStarter(cubit: media, child: scroll);
      }
      return includeHeader ? scroll : nestedPage(pageTab, scroll);
    }

    if (showBar && tabController != null) {
      return Scaffold(
        body: _ClosesSuggestionsOnScroll(
          // A page's own indicator never sees the nested scroll's overscroll.
          child: NestedRefresh(
            child: NestedScrollView(
              floatHeaderSlivers: true,
              headerSliverBuilder: (context, _) => header,
              body: TabBarView(
                controller: tabController,
                children: [
                  for (final t in tabs) buildPageFor(t, includeHeader: false),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: _ClosesSuggestionsOnScroll(
        child: buildPageFor(tab, includeHeader: true),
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
