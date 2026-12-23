import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/network_type_service.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/home_retap_signal.dart';
import '../../../core/widgets/states/telemetry_consent_card.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../communities/data/communities_repository.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/widgets/who_to_follow_card.dart';
import '../../lists/data/home_tabs_repository.dart';
import '../../lists/data/lists_repository.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../../lists/presentation/bloc/home_tabs_cubit.dart';
import '../../notifications/presentation/widgets/push_opt_in_card.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_state.dart';
import '../../posts/data/posts_repository.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../posts/presentation/drafts/pending_posts_cubit.dart';
import '../../timeline/data/timeline_repository.dart';
import '../../timeline/domain/feed_key.dart';
import '../../timeline/presentation/bloc/timeline_cubit.dart';
import '../../timeline/presentation/timeline_feed_view.dart';
import 'widgets/home_tabs_view.dart';
import 'widgets/home_top_bar.dart';
import '../../../core/session/user_ids.dart';

/// The Home timeline (section 7): the cached feed renders at
/// once, then one throttled refresh with `since_token`; pull-to-refresh,
/// resume and a 60 s foreground auto-refresh bring new posts behind an
/// "N new posts" pill. With the posts flag off the Phase 0 placeholder stays.
///
/// With `lists` on, the tab bar also carries the user's
/// pinned Lists: Following first and fixed, then the
/// pinned tabs, then "+" for Manage pinned. With either off Home is the one
/// Following feed and makes no Lists call.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isFeatureEnabled(context, kFeaturePosts)) {
      return const _HomePlaceholder();
    }
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    final tabbed = isFeatureEnabled(context, kFeatureLists);
    if (!tabbed) {
      return Scaffold(
        body: _FollowingFeed(
          viewerUserId: viewerUserId,
          // One tab: custom list tabs arrive with the Lists wave.
          tabBar: AppTabBar(
            autoWidth: true,
            style: AppTabBarStyle.primary,
            semanticLabel: 'Home timelines',
            selectedIndex: 0,
            onChanged: (_) {},
            tabs: const [AppTab(label: 'Following')],
          ),
          active: true,
        ),
      );
    }
    return BlocProvider<HomeTabsCubit>(
      create: (context) => HomeTabsCubit(
        tabs: context.read<HomeTabsRepository>(),
        network: context.read<NetworkTypeService?>(),
        lists: context.read<ListsRepository>(),
        communities: context.read<CommunitiesRepository?>(),
      ),
      child: Scaffold(
        body: HomeTabsView(
          following: (context, tabBar, active) => _FollowingFeed(
            viewerUserId: viewerUserId,
            tabBar: tabBar,
            active: active,
            showPinnedControl: true,
            includeTopBar: false,
          ),
        ),
      ),
    );
  }
}

/// The Following tab: the chronological home feed with the opt-in card and
/// "Who to follow" above it. [tabBar] is the tab row
/// of its header; [active] is false while another Home tab is shown.
class _FollowingFeed extends StatelessWidget {
  const _FollowingFeed({
    required this.viewerUserId,
    required this.tabBar,
    required this.active,
    this.showPinnedControl = false,
    this.includeTopBar = true,
  });

  /// The bar's round "Pinned timelines" button.
  final bool showPinnedControl;
  final bool includeTopBar;

  final String? viewerUserId;
  final Widget tabBar;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final sideColumnHasIt =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    return BlocProvider<TimelineCubit>(
      create: (context) {
        GraphRepository? graphRepo;
        try {
          graphRepo = context.read<GraphRepository>();
        } on ProviderNotFoundException {
          graphRepo = null;
        }
        EngagementCubit? engagementCubit;
        try {
          engagementCubit = context.read<EngagementCubit>();
        } on ProviderNotFoundException {
          engagementCubit = null;
        }
        return TimelineCubit(
          feed: const FeedKey.home(),
          timeline: context.read<TimelineRepository>(),
          posts: context.read<PostsRepository>(),
          viewerUserId: viewerUserId,
          engagement: engagementCubit,
          relationshipChanges: graphRepo == null
              ? null
              : relationshipChangesOf(graphRepo),
        )..load();
      },
      child: MultiBlocListener(
        listeners: [
          BlocListener<PendingPostsCubit, List<PendingPost>>(
            // A pending post left the list: it was stored (or rolled back), so
            // re-read the cache, with no RPC.
            // (A post that turned "Posted" is stored too: show it at once.)
            listenWhen: (before, after) =>
                after.length < before.length ||
                after
                        .where((p) => p.status == PendingPostStatus.posted)
                        .length >
                    before
                        .where((p) => p.status == PendingPostStatus.posted)
                        .length,
            listener: (context, _) =>
                context.read<TimelineCubit>().reloadFromCache(),
          ),
          BlocListener<OnboardingBloc, OnboardingState>(
            // The profile can load after the cubit was created: without the
            // viewer id the user's own new posts would be held behind the pill.
            listenWhen: (before, after) => before.myUserId != after.myUserId,
            listener: (context, state) =>
                context.read<TimelineCubit>().viewerUserId = state.myUserId,
          ),
        ],
        child: TimelineFeedView(
          viewerUserId: viewerUserId,
          active: active,
          nested: !includeTopBar,
          scrollViewKey: includeTopBar
              ? null
              : const PageStorageKey('home-following'),
          retapSignal: context.read<HomeRetapSignal?>(),
          homeReferenceStyle: true,
          // A Home page can be short (muted and blocked authors are dropped,
          // refill rounds are capped): follow the next page until the view
          // can scroll, or it stalls with nothing to scroll.
          fillViewport: true,
          // Under the two header rows (top bar + tab bar).
          newPostsPillTop: HomeTopBar.belowHeaders(context),
          headerSlivers: [
            if (includeTopBar)
              ...HomeTopBar.slivers(
                context,
                phoneTitle: 'Posts',
                // Pinned timelines exist only with the tabs (lists).
                pinned: showPinnedControl,
                tabBar: tabBar,
              ),
            // No "What's your plan?" entry row (removed at the owner's
            // request, 2026-12-05): posting is the pencil button.
            // One opt-in card above the feed; hidden unless the
            // notifications flag is on and push can be offered.
            const SliverToBoxAdapter(
              child: PushOptInCard(placement: PushOptInPlacement.home),
            ),
            // The telemetry consent card: same slot, push first; draws
            // nothing unless a telemetry flag is on, on Android, unasked.
            const SliverToBoxAdapter(child: TelemetryConsentCard()),
            // "Who to follow": draws nothing unless `follow_suggestions` +
            // `graph` are on and the shared list has rows. The desktop side
            // column carries it ("You might like"), so it is not repeated
            // there. The sliver stays so the ones after it keep their place.
            SliverToBoxAdapter(
              child: sideColumnHasIt
                  ? const SizedBox.shrink()
                  : WhoToFollowCard(
                      margin: EdgeInsets.fromLTRB(16, 14, 16, 6),
                      homeReferenceStyle: true,
                    ),
            ),
          ],
          emptyTitle: 'Your calm feed starts here',
          emptySubtitle:
              'No black-box algorithm, no ads. Follow people, join a '
              'community, or share your first post.',
          // Clear, welcoming ways into a live feed.
          emptyAction: const HomeEmptyActions(),
        ),
      ),
    );
  }
}

class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppPageBar(title: 'Posts'),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dynamic_feed_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Your timeline is coming soon.',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home's empty-feed actions: explore communities, nearby plans, find people,
/// or write a post.
class HomeEmptyActions extends StatelessWidget {
  const HomeEmptyActions({super.key});

  @override
  Widget build(BuildContext context) {
    final canPost = isFeatureEnabled(context, kFeaturePosts);
    final canCommunities = isFeatureEnabled(context, kFeatureCommunities);
    final canPlans = isFeatureEnabled(context, kFeatureBeacons);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        if (canCommunities)
          AppPillButton(
            label: 'Explore communities',
            compact: true,
            onPressed: () => context.go(AppRouter.communitiesPath),
          )
        else
          AppPillButton(
            label: 'Find people',
            compact: true,
            onPressed: () => context.go(AppRouter.explorePath),
          ),
        if (canPlans)
          AppPillButton(
            label: 'Nearby plans',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: () => context.go(AppRouter.plansPath),
          ),
        if (canCommunities)
          AppPillButton(
            label: 'Find people',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: () => context.go(AppRouter.explorePath),
          ),
        if (canPost)
          AppPillButton(
            label: 'Write a post',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: () => unawaited(context.push(AppRouter.composePath)),
          ),
      ],
    );
  }
}
