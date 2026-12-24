import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../features/location/presentation/location_rationale_screen.dart';
import '../../../features/location/presentation/location_settings_screen.dart';
import '../../../features/search/presentation/explore_settings_screen.dart';

import '../../../features/account/presentation/data_export_screen.dart';
import '../../../features/account/presentation/delete_account_screen.dart';
import '../../../features/moderation/presentation/account_status_screen.dart';
import '../../../features/moderation/presentation/console/moderation_console_screen.dart';
import '../../../features/auth/presentation/widgets/auth_gate.dart';
import '../../../features/engagement/domain/saved_view.dart';
import '../../../features/engagement/presentation/bookmarks_screen.dart';
import '../../../features/communities/presentation/communities_screen.dart';
import '../../../features/communities/presentation/community_members_screen.dart';
import '../../../features/communities/presentation/community_moderation_log_screen.dart';
import '../../../features/communities/presentation/community_hidden_posts_screen.dart';
import '../../../features/communities/presentation/community_pending_posts_screen.dart';
import '../../../features/communities/presentation/community_requests_screen.dart';
import '../../../features/communities/presentation/community_screen.dart';
import '../../../features/communities/presentation/create_community_screen.dart';
import '../../../features/communities/presentation/edit_community_screen.dart';
import '../../../features/beacons/presentation/beacon_people_screen.dart';
import '../../../features/beacons/presentation/beacon_screen.dart';
import '../../../features/beacons/presentation/beacons_screen.dart';
import '../../../features/beacons/presentation/create_beacon_screen.dart';
import '../../../features/beacons/presentation/edit_beacon_screen.dart';
import '../../../features/beacons/presentation/my_beacons_screen.dart';
import '../../../features/lists/presentation/discover_lists_screen.dart';
import '../../../features/lists/presentation/list_detail_screen.dart';
import '../../../features/lists/presentation/list_members_screen.dart';
import '../../../features/lists/presentation/lists_screen.dart';
import '../../../features/rankings/domain/ranking_models.dart';
import '../../../features/rankings/presentation/screens/creator_rank_screen.dart';
import '../../../features/rankings/presentation/screens/rankings_screen.dart';
import '../../../features/lists/presentation/user_lists_screen.dart';
import '../../../features/graph/presentation/follow_requests_screen.dart';
import '../../../features/graph/presentation/graph_list_screen.dart';
import '../../../features/graph/presentation/managed_accounts_screen.dart';
import '../../../features/home/presentation/home_screen.dart';
import '../../../features/messages/presentation/conversations_screen.dart';
import '../../../features/search/domain/search_results_tab.dart';
import '../../../features/search/presentation/search_results_screen.dart';
import '../../../features/notifications/presentation/notification_settings_screen.dart';
import '../../../features/notifications/presentation/notifications_screen.dart';
import '../../../features/search/domain/explore_tab.dart';
import '../../../features/search/domain/search_routes.dart';
import '../../../features/search/presentation/explore_screen.dart';
import '../../../features/search/presentation/explore_trending_screen.dart';
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../features/posts/presentation/thread/post_detail_screen.dart';
import '../shell_entries.dart';
import '../../../features/creator_studio/presentation/creator_studio_screen.dart';
import '../../../features/profile/presentation/change_handle_screen.dart';
import '../../../features/profile/presentation/edit_profile_screen.dart';
import '../../../features/profile/presentation/profile_screen.dart';
import '../../../features/settings/domain/settings_categories.dart';
import '../../../features/settings/presentation/data_usage_screen.dart';
import '../../../features/settings/presentation/encryption_about_screen.dart';
import '../../../features/settings/presentation/encryption_settings_screen.dart';
import '../../../features/settings/presentation/reset_encryption_screen.dart';
import '../../../features/settings/presentation/message_settings_screen.dart';
import '../../../features/settings/presentation/settings_screen.dart';
import '../../../features/settings/presentation/sign_in_methods_screen.dart';
import '../main_shell.dart';
import '../app_router.dart';
import '../../session/user_ids.dart';

/// The StatefulShellRoute with every route that renders inside the navigation
/// chrome. Primary tabs live in their own [StatefulShellBranch]es so switching
/// tabs preserves each tab's widget tree, scroll position, and local Cubits.
RouteBase shellRoute({
  required OnboardingBloc onboardingBloc,
}) => StatefulShellRoute.indexedStack(
  builder: (context, state, navigationShell) => MainShell(
    location: state.matchedLocation,
    // The query too: Settings' list pane reads its `?c=`.
    uri: state.uri,
    navigationShell: navigationShell,
    child: navigationShell,
  ),
  branches: [
    // Branch 0: Home
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.homePath,
          builder: (context, state) => const AuthGate(child: HomeScreen()),
        ),
        GoRoute(
          path: AppRouter.followRequestsPath,
          builder: (context, state) =>
              const AuthGate(child: FollowRequestsScreen()),
        ),
      ],
    ),
    // Branch 1: Explore
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.explorePath,
          // `?tag=go`: the search results for `#go`. A tag that is not one
          // hashtag is ignored and Explore opens.
          redirect: (context, state) {
            final tag = exploreTagOfLink(state.uri.queryParameters['tag']);
            return tag == null ? null : searchResultsLocation('#$tag');
          },
          builder: (context, state) => AuthGate(
            child: ExploreScreen(
              // `?tab=nearby` (or for-you, photos) picks the tab.
              initialTab: exploreTabOfLink(state.uri.queryParameters['tab']),
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.exploreSettingsPath,
          builder: (context, state) =>
              const AuthGate(child: ExploreSettingsScreen()),
        ),
        GoRoute(
          path: AppRouter.exploreTrendingPath,
          builder: (context, state) =>
              const AuthGate(child: ExploreTrendingScreen()),
        ),
        GoRoute(
          path: AppRouter.searchRoute,
          builder: (context, state) {
            final query = state.uri.queryParameters['q'] ?? '';
            return AuthGate(
              child: SearchResultsScreen(
                query: query,
                initialTab: SearchResultsTab.fromQuery(
                  state.uri.queryParameters['tab'],
                  query: query,
                ),
              ),
            );
          },
        ),
      ],
    ),
    // Branch 2: Plans (beacons)
    StatefulShellBranch(
      routes: [
        // Plans (beacons): `/plans/new` before `/plans/:id`.
        GoRoute(
          path: AppRouter.plansPath,
          builder: (context, state) => const AuthGate(child: BeaconsScreen()),
        ),
        GoRoute(
          path: AppRouter.planNewPath,
          builder: (context, state) => AuthGate(
            child: CreateBeaconScreen(
              communityId: state.uri.queryParameters['community'],
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.plansMinePath,
          builder: (context, state) => const AuthGate(child: MyBeaconsScreen()),
        ),
        GoRoute(
          path: '/plans/:id',
          builder: (context, state) => AuthGate(
            child: BeaconScreen(beaconId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/plans/:id/people',
          builder: (context, state) => AuthGate(
            child: BeaconPeopleScreen(beaconId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/plans/:id/edit',
          builder: (context, state) => AuthGate(
            child: EditBeaconScreen(beaconId: state.pathParameters['id']!),
          ),
        ),
      ],
    ),
    // Branch 3: Rankings
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.rankingsPath,
          builder: (context, state) => const AuthGate(child: RankingsScreen()),
        ),
        GoRoute(
          path: '${AppRouter.rankingsPath}/creator/:handle',
          builder: _creatorRank,
        ),
        GoRoute(
          path: '${AppRouter.rankingsPath}/creator/:handle/:window',
          builder: _creatorRank,
        ),
        GoRoute(
          path: '${AppRouter.rankingsPath}/:scope/:geo/:window/:category',
          builder: (context, state) => AuthGate(
            child: RankingsScreen(
              link: RankingsBoardLink.parse(state.pathParameters),
            ),
          ),
        ),
      ],
    ),
    // Branch 4: Messages
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.messagesPath,
          builder: (context, state) => AuthGate(
            child: ConversationsScreen(
              onOpenConversation: (id) =>
                  context.push(AppRouter.messagePath(id)),
              onNewMessage: () => context.push(AppRouter.messageNewPath),
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.messageRequestsPath,
          builder: (context, state) => AuthGate(
            child: ConversationsScreen(
              folder: Folder.FOLDER_REQUESTS,
              // The thread's split page (840-1199dp) keeps the Requests
              // list beside it; the extra changes nothing elsewhere.
              onOpenConversation: (id) => context.push(
                AppRouter.messagePath(id),
                extra: Folder.FOLDER_REQUESTS,
              ),
              // The band B placeholder's action.
              onNewMessage: () => context.push(AppRouter.messageNewPath),
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.messageArchivedPath,
          builder: (context, state) => AuthGate(
            child: ConversationsScreen(
              folder: Folder.FOLDER_ARCHIVED,
              onOpenConversation: (id) => context.push(
                AppRouter.messagePath(id),
                extra: Folder.FOLDER_ARCHIVED,
              ),
              onNewMessage: () => context.push(AppRouter.messageNewPath),
            ),
          ),
        ),
      ],
    ),
    // Branch 5: Notifications
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.notificationsPath,
          builder: (context, state) =>
              const AuthGate(child: NotificationsScreen()),
        ),
      ],
    ),
    // Branch 6: Secondary & shared shell routes
    StatefulShellBranch(
      routes: [
        GoRoute(
          path: AppRouter.bookmarksPath,
          builder: (context, state) => AuthGate(
            // `?tab=` names a chip; the screen ignores one its flag hides.
            child: BookmarksScreen(
              initialView: SavedView.fromQuery(
                state.uri.queryParameters['tab'],
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.listsPath,
          builder: (context, state) => const AuthGate(child: ListsScreen()),
        ),
        GoRoute(
          path: AppRouter.discoverListsPath,
          builder: (context, state) =>
              const AuthGate(child: DiscoverListsScreen()),
        ),
        GoRoute(
          path: '/lists/:id',
          builder: (context, state) => AuthGate(
            child: ListDetailScreen(listId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: AppRouter.communitiesPath,
          builder: (context, state) =>
              const AuthGate(child: CommunitiesScreen()),
        ),
        GoRoute(
          path: AppRouter.communityNewPath,
          builder: (context, state) =>
              const AuthGate(child: CreateCommunityScreen()),
        ),
        GoRoute(
          path: '/communities/:id',
          builder: (context, state) => AuthGate(
            child: CommunityScreen(communityId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/communities/:id/edit',
          builder: (context, state) => AuthGate(
            child: EditCommunityScreen(
              communityId: state.pathParameters['id']!,
              args: state.extra is EditCommunityArgs
                  ? state.extra! as EditCommunityArgs
                  : null,
            ),
          ),
        ),
        GoRoute(
          path: '/communities/:id/members',
          builder: (context, state) => AuthGate(
            child: CommunityMembersScreen(
              communityId: state.pathParameters['id']!,
              startOnLog: state.uri.queryParameters['tab'] == 'moderation-log',
            ),
          ),
        ),
        GoRoute(
          path: '/communities/:id/moderation-log',
          builder: (context, state) => AuthGate(
            child: CommunityModerationLogScreen(
              communityId: state.pathParameters['id']!,
            ),
          ),
        ),
        GoRoute(
          path: '/communities/:id/hidden-posts',
          builder: (context, state) => AuthGate(
            child: CommunityHiddenPostsScreen(
              communityId: state.pathParameters['id']!,
            ),
          ),
        ),
        GoRoute(
          path: '/communities/:id/requests',
          builder: (context, state) => AuthGate(
            child: CommunityRequestsScreen(
              communityId: state.pathParameters['id']!,
            ),
          ),
        ),
        GoRoute(
          path: '/communities/:id/pending',
          builder: (context, state) => AuthGate(
            child: CommunityPendingPostsScreen(
              communityId: state.pathParameters['id']!,
            ),
          ),
        ),
        GoRoute(
          path: '/lists/:id/members',
          builder: (context, state) => AuthGate(
            child: ListMembersScreen(listId: state.pathParameters['id']!),
          ),
        ),
        if (kVisibleShells.contains(ShellKind.creatorStudio))
          GoRoute(
            path: AppRouter.creatorStudioPath,
            builder: (context, state) =>
                const AuthGate(child: CreatorStudioScreen()),
          ),
        GoRoute(
          path: '/u/:userId',
          builder: (context, state) => AuthGate(
            child: ProfileScreen(userId: state.pathParameters['userId']!),
          ),
        ),
        GoRoute(
          path: '/u/:userId/lists',
          builder: (context, state) => AuthGate(
            child: UserListsScreen(
              userId: state.pathParameters['userId']!,
              handle: state.extra as String?,
            ),
          ),
        ),
        GoRoute(
          path: '/post/:id',
          builder: (context, state) => AuthGate(
            child: PostDetailScreen(postId: state.pathParameters['id']!),
          ),
        ),
        GoRoute(
          path: '/profile/:handle',
          builder: (context, state) => AuthGate(
            child: ProfileScreen(handle: state.pathParameters['handle']!),
          ),
        ),
        GoRoute(
          path: '/profile/:handle/followers',
          builder: (context, state) => AuthGate(
            child: GraphListScreen.forRoute(
              handle: state.pathParameters['handle']!,
              extra: state.extra,
              initialTab: GraphListTab.followers,
              viewerUserId: onboardingBloc.state.myUserId,
            ),
          ),
        ),
        GoRoute(
          path: '/profile/:handle/following',
          builder: (context, state) => AuthGate(
            child: GraphListScreen.forRoute(
              handle: state.pathParameters['handle']!,
              extra: state.extra,
              initialTab: GraphListTab.following,
              viewerUserId: onboardingBloc.state.myUserId,
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.settingsPath,
          // `?c=<category>` opens a category on the tablet layout; every other
          // layout ignores it.
          builder: (context, state) => AuthGate(
            child: SettingsScreen(
              categoryId: state.uri.queryParameters[kSettingsCategoryParam],
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.blockedAccountsPath,
          builder: (context, state) =>
              const AuthGate(child: BlockedAccountsScreen()),
        ),
        GoRoute(
          path: AppRouter.exportDataPath,
          builder: (context, state) =>
              const AuthGate(child: DataExportScreen()),
        ),
        GoRoute(
          path: AppRouter.accountStatusPath,
          builder: (context, state) =>
              const AuthGate(child: AccountStatusScreen()),
        ),
        // The console checks the staff role itself (and the server on every
        // call); a non-staff caller sees "This page is for moderators".
        GoRoute(
          path: AppRouter.moderationPath,
          builder: (context, state) =>
              const AuthGate(child: ModerationConsoleScreen()),
        ),
        GoRoute(
          path: AppRouter.moderationCaseTemplate,
          builder: (context, state) => AuthGate(
            child: ModerationCaseScreen(
              caseId: state.pathParameters['id'] ?? '',
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.mutedAccountsPath,
          builder: (context, state) =>
              const AuthGate(child: MutedAccountsScreen()),
        ),
        GoRoute(
          path: AppRouter.editProfilePath,
          builder: (context, state) =>
              const AuthGate(child: EditProfileScreen()),
        ),
        GoRoute(
          path: AppRouter.changeHandlePath,
          builder: (context, state) => AuthGate(
            child: ChangeHandleScreen(
              returnToEditProfile: state.extra == AppRouter.editProfilePath,
            ),
          ),
        ),
        GoRoute(
          path: AppRouter.signInMethodsPath,
          builder: (context, state) =>
              const AuthGate(child: SignInMethodsScreen()),
        ),
        GoRoute(
          path: AppRouter.deleteAccountPath,
          builder: (context, state) =>
              const AuthGate(child: DeleteAccountScreen()),
        ),
        GoRoute(
          path: AppRouter.notificationSettingsPath,
          builder: (context, state) =>
              const AuthGate(child: NotificationSettingsScreen()),
        ),
        GoRoute(
          path: AppRouter.messageSettingsPath,
          builder: (context, state) =>
              const AuthGate(child: MessageSettingsScreen()),
        ),
        GoRoute(
          path: AppRouter.encryptionSettingsPath,
          builder: (context, state) =>
              const AuthGate(child: EncryptionSettingsScreen()),
        ),
        GoRoute(
          path: AppRouter.resetEncryptionPath,
          builder: (context, state) =>
              const AuthGate(child: ResetEncryptionScreen()),
        ),
        GoRoute(
          path: AppRouter.encryptionAboutPath,
          builder: (context, state) =>
              const AuthGate(child: EncryptionAboutScreen()),
        ),
        GoRoute(
          path: AppRouter.dataUsagePath,
          builder: (context, state) => const AuthGate(child: DataUsageScreen()),
        ),
        GoRoute(
          path: AppRouter.locationSettingsPath,
          builder: (context, state) =>
              const AuthGate(child: LocationSettingsScreen()),
        ),
        GoRoute(
          path: AppRouter.locationConsentPath,
          builder: (context, state) =>
              const AuthGate(child: LocationRationaleScreen()),
        ),
      ],
    ),
  ],
);

Widget _creatorRank(BuildContext context, GoRouterState state) => AuthGate(
  child: CreatorRankScreen(
    // Another person or period is another page.
    key: ValueKey(state.uri.path),
    handle: state.pathParameters['handle']!,
    window: rankingWindowOf(state.pathParameters['window']),
  ),
);
