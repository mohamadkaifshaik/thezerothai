import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/widgets.dart';

import '../../features/beacons/domain/beacons_feature_flag.dart';
import '../../features/beacons/presentation/bloc/plans_session.dart';
import '../../features/beacons/presentation/widgets/cards/next_plans_card.dart';
import '../../features/beacons/presentation/widgets/cards/upcoming_plans_card.dart';
import '../../features/graph/presentation/widgets/who_to_follow_card.dart';
import '../../features/lists/data/home_tabs_repository.dart';
import '../../features/lists/domain/lists_feature_flag.dart';
import '../../features/lists/presentation/widgets/discover_lists_card.dart';
import '../../features/lists/presentation/widgets/home_tabs_card.dart';
import '../../features/notifications/presentation/widgets/follow_requests_card.dart'
    show followRequestsCardAllowed;
import '../../features/notifications/presentation/widgets/follow_requests_side_card.dart';
import '../../features/posts/domain/posts_feature_flag.dart';
import '../../features/profile/presentation/widgets/profile_media_strip.dart'
    show ProfileMediaStripPlaceholder;
import '../../features/rankings/presentation/bloc/rankings_cubit.dart';
import '../../features/rankings/presentation/widgets/board_peek_card.dart';
import '../../features/rankings/presentation/widgets/your_place.dart';
import '../../features/search/presentation/widgets/trends/whats_happening_card.dart';
import '../../features/timeline/domain/profile_tabs_feature_flag.dart';
import '../feature_flags/feature_flags.dart';
import '../widgets/shell/context_pane_slots.dart';
import 'app_router.dart';

/// Which page the side column stands beside.
enum ShellSidePage {
  home,
  notifications,
  post,
  explore,
  trending,
  search,
  rankings,
  ownProfile,
  otherProfile,
  ownPeople,
  lists,
  list,
  communities,
  community,

  /// My plans, the people of a plan, and the plan forms.
  plan,

  /// Any other page: plans to join and what people talk about.
  other;

  /// The page at [location]; [own] is whether a profile there is the viewer's.
  factory ShellSidePage.at(String location, {required bool own}) =>
      switch (Uri.parse(location).pathSegments
          .where((s) => s.isNotEmpty)
          .toList()) {
        ['home'] => home,
        ['notifications'] => notifications,
        ['post', _] => post,
        ['explore'] => explore,
        ['explore', 'trending'] => trending,
        ['search'] => search,
        ['rankings', ...] => rankings,
        ['profile' || 'u', _] => own ? ownProfile : otherProfile,
        ['profile', _, 'followers' || 'following'] when own => ownPeople,
        ['lists'] => lists,
        ['lists', final id] ||
        ['lists', final id, 'members'] when id != 'discover' => list,
        ['communities'] => communities,
        ['communities', ...] => community,
        ['plans', _, ...] => plan,
        _ => other,
      };

  /// Whether the app's links stand under the boxes: on the pages one lands
  /// on, some of them on a [desktop] only.
  bool links({required bool desktop}) => switch (this) {
    post || explore || other => true,
    home || notifications || ownProfile || communities || community => desktop,
    _ => false,
  };
}

/// The boxes beside [page] ([location]), top to bottom, as its design has
/// them. Each hides itself while it has nothing to say. A page that knows more
/// lends boxes of its own ([ContextPaneSlot], or the whole column with a
/// `ShellSideColumnLease`). [under] is the page the rail opened.
List<Widget> shellSideBoxes(
  BuildContext context, {
  required ShellSidePage page,
  required String location,
  required String under,
  required bool desktop,
}) {
  final plans = isFeatureEnabled(context, kFeatureBeacons)
      ? context.read<PlansSession?>()
      : null;
  Widget slot() => ContextPaneSlot(location: location);
  // A page pushed over Notifications hides its requests but keeps them
  // mounted, so coming back asks nothing again.
  final requests =
      page == ShellSidePage.notifications || page == ShellSidePage.ownPeople;
  return [
    if ((requests || under == AppRouter.notificationsPath) &&
        followRequestsCardAllowed(context))
      Visibility(
        key: const ValueKey('side-follow-requests'),
        visible: requests,
        maintainState: true,
        child: const FollowRequestsSideCard(),
      ),
    ...switch (page) {
      ShellSidePage.home => [
        if (plans != null) NextPlansCard(session: plans),
        WhatsHappeningCard(rows: desktop ? 4 : 3),
        if (desktop) const WhoToFollowCard(),
      ],
      ShellSidePage.notifications => [
        if (plans != null) NextPlansCard(session: plans),
        if (desktop) const WhatsHappeningCard(rows: 3),
      ],
      ShellSidePage.post => [
        if (plans != null)
          UpcomingPlansCard(session: plans, nearbyTitle: 'More plans nearby'),
        // The people of the conversation.
        if (desktop) slot(),
      ],
      ShellSidePage.explore => const [
        WhatsHappeningCard(rows: 5, leading: true),
        WhoToFollowCard(title: 'People to follow'),
      ],
      ShellSidePage.trending => [
        if (plans != null) UpcomingPlansCard(session: plans),
        const WhoToFollowCard(),
      ],
      ShellSidePage.search => [
        // The search's filters.
        slot(),
        if (plans != null) UpcomingPlansCard(session: plans, rows: 2),
      ],
      ShellSidePage.rankings when context.read<RankingsCubit?>() == null =>
        const [],
      ShellSidePage.rankings => switch (_rankedCreator(location)) {
        final handle? => [BoardPeekCard(handle: handle)],
        null => [
          const YourPlaceCard(),
          if (plans != null)
            UpcomingPlansCard(
              session: plans,
              nearbyTitle: 'Plans to join',
              title: 'Plans to join',
              rows: 2,
            ),
        ],
      },
      ShellSidePage.ownProfile || ShellSidePage.otherProfile => [
        if (plans != null && page == ShellSidePage.ownProfile)
          NextPlansCard(session: plans),
        // The profile's next plan, its latest images and similar people.
        if (isFeatureEnabled(context, kFeaturePosts))
          ContextPaneSlot(
            location: location,
            placeholder: isFeatureEnabled(context, kFeatureProfileTabs)
                ? const ProfileMediaStripPlaceholder()
                : const SizedBox.shrink(),
          ),
      ],
      ShellSidePage.ownPeople => [
        const WhoToFollowCard(title: 'People you may know'),
      ],
      ShellSidePage.lists => [
        if (isFeatureEnabled(context, kFeatureLists) &&
            context.read<HomeTabsRepository?>() != null) ...[
          const HomeTabsCard(),
          if (isFeatureEnabled(context, kFeatureListFollows))
            const DiscoverListsCard(),
        ],
      ],
      ShellSidePage.communities => [
        // The plans of the viewer's communities.
        slot(),
        const WhatsHappeningCard(rows: 3),
      ],
      // These pages lend the whole column once they are read.
      ShellSidePage.list ||
      ShellSidePage.community ||
      ShellSidePage.plan => const [],
      ShellSidePage.other => [
        if (plans != null) UpcomingPlansCard(session: plans),
        const WhatsHappeningCard(rows: 4),
      ],
    },
  ];
}

/// Whose place `/rankings/creator/:handle` is about; null for a board.
String? _rankedCreator(String location) =>
    switch (Uri.parse(location).pathSegments) {
      ['rankings', 'creator', final handle, ...] => handle,
      _ => null,
    };
