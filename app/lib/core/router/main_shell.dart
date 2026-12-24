import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../icons/dz_icons.dart';

import '../../features/beacons/domain/beacons_feature_flag.dart';
import '../../features/beacons/presentation/bloc/plans_session.dart';
import '../../features/beacons/presentation/widgets/cards/happening_nearby_card.dart';
import '../../features/beacons/presentation/widgets/cards/next_plans_card.dart';
import '../../features/beacons/presentation/widgets/cards/upcoming_plans_card.dart';
import '../../features/engagement/domain/bookmarks_feature_flag.dart';
import '../../features/engagement/presentation/saved_copy.dart';
import '../../features/communities/domain/communities_feature_flag.dart';
import '../../features/lists/domain/lists_feature_flag.dart';
import '../../features/lists/data/home_tabs_repository.dart';
import '../../features/lists/presentation/widgets/discover_lists_card.dart';
import '../../features/lists/presentation/widgets/home_tabs_card.dart';
import '../../features/graph/presentation/graph_feature_flags.dart';
import '../../features/graph/presentation/widgets/who_to_follow_card.dart';
import '../../features/messages/domain/messages_list_detail.dart';
import '../../features/messages/domain/messaging_feature_flag.dart';
import '../../features/messages/presentation/bloc/conversations_session.dart';
import '../../features/messages/presentation/bloc/messages_badge_cubit.dart';
import '../../features/messages/presentation/messages_list_detail.dart';
import '../../features/notifications/domain/notifications_feature_flag.dart';
import '../../features/notifications/presentation/bloc/unread_badge_cubit.dart';
import '../../features/notifications/presentation/widgets/follow_requests_card.dart'
    show followRequestsCardAllowed;
import '../../features/notifications/presentation/widgets/follow_requests_side_card.dart';
import '../../features/account/presentation/widgets/account_restricted_view.dart';
import '../../features/auth/presentation/bloc/auth_bloc.dart';
import '../../features/auth/presentation/bloc/auth_state.dart';
import '../../features/auth/presentation/widgets/sign_in_method_unconfirmed_view.dart';
import '../../features/auth/presentation/widgets/verify_email_view.dart';
import '../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../features/onboarding/presentation/bloc/onboarding_state.dart';
import '../../features/onboarding/presentation/widgets/account_refresh_banner.dart';
import '../../features/posts/domain/posts_feature_flag.dart';
import '../../features/profile/presentation/widgets/profile_media_strip.dart'
    show ProfileMediaStripPlaceholder;
import '../../features/timeline/domain/profile_tabs_feature_flag.dart';
import '../../features/rankings/presentation/bloc/rankings_cubit.dart';
import '../../features/rankings/presentation/widgets/board_peek_card.dart';
import '../../features/rankings/presentation/widgets/your_place.dart';
import '../../features/search/domain/search_feature_flags.dart';
import '../../features/search/presentation/widgets/search/app_search_field.dart';
import '../../features/search/presentation/widgets/trends/whats_happening_card.dart';
import '../../gen/dzeroth/messaging/v1/messaging.pbenum.dart' show Folder;
import 'shell_entries.dart';
import '../../shared/widgets/primitives/layout/app_side_column.dart';
import '../feature_flags/feature_flags.dart';
import '../widgets/states/app_account_chip.dart';
import '../../features/settings/domain/settings_categories.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../widgets/shell/shell_shortcuts.dart';
import '../widgets/shell/app_drawer.dart';
import '../widgets/shell/explore_retap_signal.dart';
import '../widgets/shell/home_retap_signal.dart';
import '../widgets/shell/app_more_menu.dart';
import '../widgets/shell/context_pane_slots.dart';
import '../widgets/layout/responsive_scaffold.dart';
import '../widgets/states/privacy_policy_link.dart';
import '../widgets/shell/shell_fab.dart';
import '../widgets/shell/shell_side_column.dart';
import '../widgets/states/splash_screen.dart';
import '../widgets/shell/shell_geometry.dart';
import 'app_router.dart';
import 'back_to_home.dart';
import 'compose_gate.dart';
import 'page_below.dart';

/// The Plans pages, each with a side of its own: the list, My plans, a plan,
/// its people, New plan and Edit plan.
final _planPagesWithASide = RegExp(r'^/plans(?:/[^/]+(?:/(?:edit|people))?)?$');

/// The desktop pages that take the side column's room themselves: Plans and its
/// forms (the area and the next plans, the card of the plan being written) and
/// the moderators' queue beside its case. An article has the page to itself,
/// and its author's library stands beside it.
bool _fillsSideColumn(String location) =>
    _planPagesWithASide.hasMatch(location) ||
    location.startsWith(AppRouter.moderationPath) ||
    location.startsWith('/articles/') ||
    location.startsWith(AppRouter.articlesPath);

/// The navigation chrome around the authenticated top-level destinations.
///
/// ADR-0034: Home, Explore, Plans, Notifications and Messages (each behind
/// its flag, except Plans: it is never turned off, and with `beacons` off its
/// page shows the paused state) are the bottom bar and the first rail items;
/// Rankings, Communities, Lists, Saved, Profile and More follow on the rail and in the
/// drawer (Profile also from the avatar); Settings and Sign out live in the
/// avatar drawer (phones) and the account chip menu (wide screens), like X.
/// Wired as a `ShellRoute` builder in
/// [AppRouter] so it persists navigation state across pushes.
class MainShell extends StatelessWidget {
  const MainShell({
    super.key,
    required this.location,
    required this.child,
    this.uri,
    this.navigationShell,
    this.splitFolder,
    this.rootPage = false,
  });

  /// The matched location (a path, no query).
  final String location;
  final Widget child;

  /// Non-null when built by [StatefulShellRoute.indexedStack]: switching
  /// between primary tabs uses `goBranch` so each branch preserves its
  /// navigator, scroll positions, and screen-local Cubits.
  final StatefulNavigationShell? navigationShell;

  /// Non-null when this shell is the Messages split page: built by `ThreadRoutePage` inside the root thread route at
  /// 840-1199dp, not by the `ShellRoute`. [location] is then the thread's
  /// (`/messages/<id>`, `/messages/new/draft`), [child] the thread, and the
  /// list pane shows this folder with the open conversation selected.
  final Folder? splitFolder;

  /// True when a root route draws this shell around its own page
  /// (`ShellFramedPage`: Drafts and Scheduled on wide screens). As on the
  /// split page, [location] is the page's own, the shell navigator under it
  /// decides nothing, and back belongs to the page.
  final bool rootPage;

  /// The whole location, query included (the `ShellRoute` passes
  /// `state.uri`); defaults to [location]. Settings' list pane reads its
  /// category (`?c=`) from it.
  final Uri? uri;

  /// The destinations, in display order (primaries first, then secondaries).
  static List<_Destination> _destinationsFor({
    required bool explore,
    required bool notifications,
    required bool messages,
    required bool bookmarks,
    required bool lists,
    required bool communities,
    required bool plans,
    required bool rankings,
    void Function(BuildContext anchor)? onMore,
  }) {
    const secondary = AppNavGroup.secondary;
    // Home, Explore, Plans, Messages, Notifications are the primaries
    // (ADR-0034); Rankings, Communities, Lists, Saved, Profile, More follow
    // as secondary.
    const home = _Destination(
      _Tab.home,
      AppNavDestination(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: 'Home',
        dzIcon: DzIcons.home,
        dzFilledWhenSelected: true,
      ),
    );
    final exploreTab = explore
        ? const _Destination(
            _Tab.explore,
            AppNavDestination(
              icon: Icons.search,
              selectedIcon: Icons.manage_search,
              label: 'Explore',
              dzIcon: DzIcons.search,
            ),
          )
        : null;
    final plansTab = plans
        ? const _Destination(
            _Tab.plans,
            AppNavDestination(
              // The design's target glyph, from the bundled icon font.
              icon: Icons.track_changes,
              selectedIcon: Icons.adjust,
              label: 'Plans',
              dzIcon: DzIcons.plans,
            ),
          )
        : null;
    final rankingsTab = rankings
        ? const _Destination(
            _Tab.rankings,
            AppNavDestination(
              icon: Icons.emoji_events_outlined,
              selectedIcon: Icons.emoji_events,
              label: 'Rankings',
              // Off the phone bar: the drawer opens it.
              group: secondary,
            ),
          )
        : null;
    final notificationsTab = notifications
        ? const _Destination(
            _Tab.notifications,
            AppNavDestination(
              icon: Icons.notifications_none,
              selectedIcon: Icons.notifications,
              label: 'Notifications',
              barLabel: 'Alerts',
              dzIcon: DzIcons.bell,
              dzFilledWhenSelected: true,
            ),
          )
        : null;
    final messagesTab = messages
        ? const _Destination(
            _Tab.messages,
            AppNavDestination(
              icon: Icons.mail_outline,
              selectedIcon: Icons.mail,
              label: 'Messages',
              barLast: true,
              dzIcon: DzIcons.mail,
            ),
          )
        : null;
    final profileTab = _Destination(
      _Tab.profile,
      AppNavDestination(
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        label: 'Profile',
        // Off the phone bar: the avatar and the drawer header open it
        // (ADR-0034 section 2).
        group: secondary,
      ),
    );
    return [
      home,
      ?exploreTab,
      ?plansTab,
      ?messagesTab,
      ?notificationsTab,
      ?rankingsTab,
      if (communities)
        const _Destination(
          _Tab.communities,
          AppNavDestination(
            icon: Icons.groups_outlined,
            selectedIcon: Icons.groups,
            label: 'Communities',
            group: secondary,
          ),
        ),
      if (lists)
        const _Destination(
          _Tab.lists,
          AppNavDestination(
            icon: Icons.list_alt_outlined,
            selectedIcon: Icons.list_alt,
            label: 'Lists',
            group: secondary,
          ),
        ),
      if (bookmarks)
        const _Destination(
          _Tab.bookmarks,
          AppNavDestination(
            icon: Icons.bookmark_border,
            selectedIcon: Icons.bookmark,
            label: kSavedTitle,
            group: secondary,
          ),
        ),
      profileTab,
      // Rail only: the menu of the shell entries (Creator Studio, Premium, ...).
      // It opens a menu at the item and never navigates; below 600dp the
      // drawer carries those entries.
      if (onMore != null)
        _Destination(
          _Tab.more,
          AppNavDestination(
            icon: Icons.more_horiz,
            selectedIcon: Icons.more_horiz,
            label: 'More',
            semanticsLabel: 'More, menu',
            group: secondary,
            onActivate: onMore,
          ),
        ),
    ];
  }

  /// The selected tab, or null on screens that belong to no tab (Settings,
  /// which is not a destination).
  _Tab? _selectedTab({String? ownHandle, String? ownUserId}) {
    if (location.startsWith(AppRouter.explorePath) ||
        location == AppRouter.searchRoute ||
        // Where an article to read comes from.
        location.startsWith('/articles/')) {
      return _Tab.explore;
    }
    if (location.startsWith('/notifications')) return _Tab.notifications;
    // The inbox and its Requests folder (the shell's children). A conversation
    // and the people picker are full-screen routes outside the shell; at
    // 840-1199dp the thread routes draw a split page whose shell is given the
    // thread's location (`/messages/<id>`, `/messages/new/draft`).
    if (location == AppRouter.messagesPath ||
        location.startsWith('${AppRouter.messagesPath}/')) {
      return _Tab.messages;
    }
    if (location == AppRouter.bookmarksPath) return _Tab.bookmarks;
    if (location.startsWith(AppRouter.listsPath)) return _Tab.lists;
    if (location.startsWith(AppRouter.communitiesPath)) return _Tab.communities;
    if (location.startsWith(AppRouter.plansPath)) return _Tab.plans;
    if (location.startsWith(AppRouter.rankingsPath)) return _Tab.rankings;
    // The shell pages belong to the rail's More item. (Premium is a dialog on
    // the root navigator: the page under it keeps its own tab.)
    if (location == AppRouter.creatorStudioPath ||
        location.startsWith(AppRouter.articlesPath) ||
        location.startsWith(AppRouter.moderationPath)) {
      return _Tab.more;
    }
    if (location.startsWith('/profile') || location.startsWith('/u/')) {
      // Profile is *your* profile: someone else's page belongs to no tab
      // (it used to light Profile up, as if it were yours).
      return _isOwnProfileLocation(location, ownHandle, ownUserId)
          ? _Tab.profile
          : null;
    }
    if (location.startsWith('/settings')) return null;
    // A root page that draws the shell itself (Drafts, Scheduled) is no
    // destination.
    if (rootPage) return null;
    return _Tab.home;
  }

  @override
  Widget build(BuildContext context) {
    // An email/password user who has not verified yet never gets a GetMe (the
    // session starts at `authenticated`), so the flags stay pending for good.
    // Show the verification prompt, not the splash that waits for them; no
    // shell chrome around it, as no flag is known. (Null without an
    // AuthBloc, e.g. a shell mounted on its own.)
    final unverified = context.select<AuthBloc?, bool>(
      (bloc) => bloc?.state.status == AuthStatus.needsEmailVerification,
    );
    if (unverified) return const VerifyEmailView();
    final blockedState = context.select(
      (OnboardingBloc bloc) => (
        restricted: bloc.state.accountRestricted,
        unconfirmed: bloc.state.signInMethodUnconfirmed,
        emailRequired:
            bloc.state.status == OnboardingStatus.emailVerificationRequired,
      ),
    );
    if (blockedState.restricted) return const AccountRestrictedView();
    if (blockedState.unconfirmed) return const SignInMethodUnconfirmedView();
    if (blockedState.emailRequired) return const VerifyEmailView();
    // Until GetMe has said which features are on, every flag reads off: the
    // Home placeholder would flash. Hold the splash.
    final pending = context.select(
      (OnboardingBloc bloc) => bloc.state.featuresPending,
    );
    if (pending) return const SplashScreen();
    // The pages under the shell offer their floating button here.
    // Back from any destination other than Home goes Home; from Home it exits.
    // (Not on the Messages split page: back there belongs to the thread.)
    return BackToHome(
      enabled:
          splitFolder == null && !rootPage && location != AppRouter.homePath,
      child: ShellFabHost(child: Builder(builder: _build)),
    );
  }

  /// The phone's floating button at [location]: Home's New post, else the
  /// action the page offers (Plans, Messages, Lists, a
  /// community), else none (Profile, Explore, Notifications...).
  ShellFabAction? _fabAt(
    BuildContext context, {
    required bool canCompose,
    required VoidCallback openCompose,
  }) {
    // The page on top decides: a page pushed over another one of the shell
    // (a community over Communities, a profile over Home) has its own button
    // or none, never the one underneath. The pages key their action by their
    // own location, which is the top one's.
    final location = _shellTopLocation(context) ?? this.location;
    final registry = ShellFabScope.watch(context);
    if (location == AppRouter.homePath) {
      return canCompose && registry?.fallbackSuppressedAt(location) != true
          ? ShellFabAction(
              tooltip: 'New post',
              icon: Icons.edit_outlined,
              dzIcon: DzIcons.compose,
              onPressed: openCompose,
            )
          : null;
    }
    final offered = registry?.actionAt(location);
    if (registry == null || offered == null) return null;
    // Read when pressed: the page may have published a fresh callback.
    return ShellFabAction(
      tooltip: offered.tooltip,
      icon: offered.icon,
      dzIcon: offered.dzIcon,
      dzIconSize: offered.dzIconSize,
      onPressed: () => registry.actionAt(location)?.onPressed(),
    );
  }

  Widget _build(BuildContext context) {
    final ownIdentity = context.select(
      (OnboardingBloc bloc) => (
        handle: bloc.state.profile?.handle,
        userId: bloc.state.profile?.userId,
      ),
    );
    final ownHandle = ownIdentity.handle;

    final refreshFailed = context.select(
      (OnboardingBloc bloc) => bloc.state.refreshFailed,
    );
    final canCompose = canComposeAt(context, location);
    final pinnedCommunitySelected =
        (_shellTopLocation(context) ?? location) == AppRouter.homePath &&
        ShellFabScope.watch(context)
                ?.fallbackSuppressedAt(AppRouter.homePath) ==
            true;

    final notificationsEnabled = isFeatureEnabled(
      context,
      kFeatureNotifications,
    );
    // The badge cubit is read only when the tab exists.
    final unread = notificationsEnabled
        ? context.select((UnreadBadgeCubit cubit) => cubit.state)
        : 0;
    // Messages: `messaging` on for the caller. The badge cubit is read only
    // when the tab exists.
    final messagingOn = isFeatureEnabled(context, kFeatureMessaging);
    // A build below the server's floor keeps the destination: it opens the
    // update prompt (no badge: nothing is fetched).
    final messagesEnabled =
        messagingOn || featureNeedsUpdate(context, kFeatureMessaging);
    final unreadMessages = messagingOn
        ? context.select((MessagesBadgeCubit cubit) => cubit.state)
        : 0;
    // Bookmarks entry points (rail here, drawer row): `bookmarks` on for
    // the caller, and `posts` (the route needs it).
    final bookmarksEntry =
        isFeatureEnabled(context, kFeatureBookmarks) &&
        isFeatureEnabled(context, kFeaturePosts);
    // Explore: `search` on, second after Home.
    final exploreEntry = isFeatureEnabled(context, kFeatureSearch);
    final shellEntries = shellEntriesFor(context);
    // The tablet shell (600-1199dp).
    final band = ShellBand.of(MediaQuery.sizeOf(context).width);
    final tabletLayout = band.isTablet;
    // More's own rows: the shell entries and Articles (`posts`).
    final moreHasOwnRows =
        shellEntries.isNotEmpty || isFeatureEnabled(context, kFeaturePosts);
    final tabs = _destinationsFor(
      explore: exploreEntry,
      notifications: notificationsEnabled,
      messages: messagesEnabled,
      bookmarks: bookmarksEntry,
      lists: isFeatureEnabled(context, kFeatureLists),
      communities: isFeatureEnabled(context, kFeatureCommunities),
      // Never gated on `beacons` (ADR-0034 section 4).
      plans: true,
      rankings: true,
      // The tablet rail keeps More whenever it has rows, folded secondary
      // destinations included (a short window); `AppNavRail` hides it when
      // it has none.
      onMore: moreHasOwnRows || tabletLayout
          ? (anchor) => AppMoreMenu.show(anchor, entries: shellEntries)
          : null,
    );
    final selected = _selectedTab(
      ownHandle: ownHandle,
      ownUserId: ownIdentity.userId,
    );
    final selectedIndex = selected == null
        ? null
        : tabs.indexWhere((t) => t.tab == selected);
    final destinations = [
      for (final t in tabs)
        if (t.tab == _Tab.notifications && unread > 0)
          AppNavDestination(
            icon: t.destination.icon,
            selectedIcon: t.destination.selectedIcon,
            label: t.destination.label,
            badgeLabel: unreadBadgeLabel(unread),
            badgeSemanticLabel: '${unreadBadgeLabel(unread)} unread',
            dzIcon: t.destination.dzIcon,
            dzFilledWhenSelected: t.destination.dzFilledWhenSelected,
            barLabel: t.destination.barLabel,
            barLast: t.destination.barLast,
            group: t.destination.group,
          )
        else if (t.tab == _Tab.messages && unreadMessages > 0)
          AppNavDestination(
            icon: t.destination.icon,
            selectedIcon: t.destination.selectedIcon,
            label: t.destination.label,
            dzIcon: t.destination.dzIcon,
            dzFilledWhenSelected: t.destination.dzFilledWhenSelected,
            barLabel: t.destination.barLabel,
            barLast: t.destination.barLast,
            group: t.destination.group,
            badgeLabel: unreadBadgeLabel(unreadMessages),
            badgeSemanticLabel: unreadMessages == 1
                ? '1 unread conversation'
                : '${unreadBadgeLabel(unreadMessages)} unread conversations',
          )
        else
          t.destination,
    ];

    void openCompose() => context.push(AppRouter.composePath);
    // Settings is master-detail from 1200dp (the list beside the open page),
    // On the tablet layout it is list-detail from
    // 840dp (band B): the categories beside the category or leaf page, which
    // the route draws itself (`SettingsScreen`), so the shell navigator is
    // never swapped out. The scaffold and `SettingsScreen` take the same
    // 840 / 1200 decisions from the same flags and width.
    final onSettings = isSettingsLocation(location);
    // Creator Studio, Calls and Advertise sit in the same master-detail on
    // the desktop, as rows of the categories list, with their own routes.
    final onSidePage = isSettingsSidePage(location);
    final masterDetail =
        (onSettings || onSidePage) && band == ShellBand.desktop;
    final settingsListDetail =
        tabletLayout && onSettings && band == ShellBand.expanded;
    // The split page is a root route: the shell navigator under it belongs
    // to another page, so its top page decides nothing here.
    final split = splitFolder != null || rootPage;
    // Messages is list-detail from 840dp, band B and desktop (T6, roadmap
    // P1-4), with the app's hoisted folders (`ConversationsSession`): on the
    // shell's `/messages` and `/messages/requests` (read from the shell
    // navigator's top page) beside the route's placeholder, and in
    // the split page beside the thread.
    final messagesListDetail =
        ((tabletLayout && band == ShellBand.expanded) ||
            band == ShellBand.desktop) &&
        context.read<ConversationsSession?>() != null &&
        !featureNeedsUpdate(context, kFeatureMessaging);
    final messagesMaster = !messagesListDetail
        ? null
        : split
        ? splitFolder
        : messagesShellMasterFolder(_shellTopLocation(context) ?? location);

    // The desktop side column's route: the shell navigator's top page (a
    // profile pushed over Home decides), else the matched location.
    final sidePaneLocation = split
        ? location
        : _shellTopLocation(context) ?? location;
    final postPage = _isPostPage(sidePaneLocation);

    void goBranchOrPath(int branchIndex, String fallbackPath) {
      final shell = navigationShell;
      if (shell != null && !rootPage && splitFolder == null) {
        shell.goBranch(
          branchIndex,
          initialLocation: shell.currentIndex == branchIndex,
        );
      } else {
        context.go(fallbackPath);
      }
    }

    void select(int index) {
      switch (tabs[index].tab) {
        case _Tab.home:
          // Home again, with Home itself on top (no page pushed over it): the
          // feed scrolls to the top, or refreshes when it is there already.
          final retap = context.read<HomeRetapSignal?>();
          if (selected == _Tab.home &&
              location == AppRouter.homePath &&
              (_shellTopLocation(context) ?? location) == location &&
              retap != null) {
            retap.retap();
          } else {
            goBranchOrPath(0, '/home');
          }
        case _Tab.explore:
          // Explore again, with Explore itself on top (no page pushed over
          // it): the Explore tab's grid scrolls to the top, or refreshes the
          // feed when it is there already (the For you tab ignores it).
          final retap = context.read<ExploreRetapSignal?>();
          if (selected == _Tab.explore &&
              location == AppRouter.explorePath &&
              (_shellTopLocation(context) ?? location) == location &&
              retap != null) {
            retap.retap();
          } else {
            goBranchOrPath(1, AppRouter.explorePath);
          }
        case _Tab.plans:
          goBranchOrPath(2, AppRouter.plansPath);
        case _Tab.rankings:
          goBranchOrPath(3, AppRouter.rankingsPath);
        case _Tab.messages:
          goBranchOrPath(4, AppRouter.messagesPath);
        case _Tab.notifications:
          goBranchOrPath(5, AppRouter.notificationsPath);
        case _Tab.lists:
          context.go(AppRouter.listsPath);
        case _Tab.communities:
          context.go(AppRouter.communitiesPath);
        case _Tab.bookmarks:
          context.go(AppRouter.bookmarksPath);
        case _Tab.more:
          // Opens a menu through `onActivate`; never navigates.
          break;
        case _Tab.profile:
          context.go(
            ownHandle == null || ownHandle.isEmpty
                ? '/home'
                : '/profile/$ownHandle',
          );
      }
    }

    // The slots through which a page lends the context pane sections built
    // over its own state (T8a). Present at every width and in every mode, so
    // the tree around the shell navigator keeps its shape.
    // The viewer's own Followers and Following: requests and people to follow
    // stand beside them.
    final ownPeople =
        _isPeopleOfProfile(sidePaneLocation) &&
        _isOwnProfileLocation(sidePaneLocation, ownHandle, ownIdentity.userId);
    final otherProfile =
        _isProfileHomeLocation(sidePaneLocation) &&
        !_isOwnProfileLocation(sidePaneLocation, ownHandle, ownIdentity.userId);
    // The search pill: `search` on, except on Explore and
    // the search results, where the pill is in the centre header (desktop
    // SearchResults has none in the side column).
    final Widget? searchPill =
        exploreEntry &&
            !location.startsWith(AppRouter.explorePath) &&
            location != AppRouter.searchRoute
        ? const AppSearchField()
        : null;
    final sideLinks = [
      AppSideLink(
        label: 'Settings',
        onTap: () => context.go(AppRouter.settingsPath),
      ),
      AppSideLink(
        label: 'Privacy Policy',
        onTap: () => launchPrivacyPolicy(context),
      ),
    ];
    return ShellShortcuts(
      onNewPost: canCompose ? openCompose : null,
      onSearchElsewhere: exploreEntry
          ? () => context.go(AppRouter.explorePath)
          : null,
      goShortcuts: [
        for (final (i, d) in tabs.indexed)
          if (_goKeys[d.tab] case final key?)
            ShellGoShortcut(
              key: key,
              label: d.destination.label,
              onGo: () => select(i),
            ),
      ],
      child: ContextPaneSlotsHost(
        child: ResponsiveScaffold(
          hideBottomBarOnScroll: !pinnedCommunitySelected,
          showBottomBar: const {
            AppRouter.homePath,
            AppRouter.explorePath,
            AppRouter.plansPath,
            AppRouter.plansMinePath,
            AppRouter.notificationsPath,
            AppRouter.messagesPath,
          }.contains(_shellTopLocation(context) ?? location),
          moreHasOwnRows: moreHasOwnRows,
          // A short tablet rail folds Lists, Communities, Saved and Profile
          // into More: they head its menu and open as from the rail.
          onMoreFolded: (anchor, folded) => AppMoreMenu.show(
            anchor,
            entries: shellEntries,
            folded: [
              for (final i in folded)
                AppMoreMenuFoldedRow(
                  icon: tabs[i].destination.icon,
                  label: tabs[i].destination.label,
                  selected: tabs[i].tab == selected,
                  onSelected: () => select(i),
                ),
            ],
          ),
          // The thread lends the peer's boxes to the side column; keep it
          // beside the Messages list where the window fits both.
          sideBesideMaster: messagesMaster != null,
          widePage: _fillsSideColumn(sidePaneLocation),
          masterPane: masterDetail
              // The desktop mock: the categories beside the open one (Your
              // account when none is chosen) or its leaf page.
              ? SettingsCategoriesPane(
                  selected: onSidePage
                      ? null
                      : settingsCategoryForUri(uri ?? Uri.parse(location)) ??
                            (location == AppRouter.settingsPath
                                ? SettingsCategory.account
                                : null),
                  sidePages: shellEntries,
                  selectedSidePage: onSidePage ? location : null,
                )
              : settingsListDetail
              ? SettingsCategoriesPane(
                  selected: settingsCategoryForUri(uri ?? Uri.parse(location)),
                )
              : messagesMaster != null
              ? ConversationsListPane(
                  // The folder decides the list; a new folder is a new list.
                  key: ValueKey(messagesMaster),
                  folder: messagesMaster,
                  selectedId: split ? messagesThreadIdOf(location) : null,
                  selectedGroupId: split ? messagesGroupIdOf(location) : null,
                  split: split,
                )
              : null,
          selectedIndex: selectedIndex == null || selectedIndex < 0
              ? null
              : selectedIndex,
          onCompose: canCompose ? openCompose : null,
          fab: _fabAt(
            context,
            canCompose: canCompose,
            openCompose: openCompose,
          ),
          // A community's page draws its cover, and a profile its hero, under the
          // status bar on a phone
          // (while the account banner is up, the banner needs the inset).
          extendBodyUnderStatusBar:
              (isCommunityPageAt(location) ||
                  isProfilePageAt(_shellTopLocation(context) ?? location)) &&
              !refreshFailed,
          drawer: const AppDrawer(),
          accountChipBuilder: (extended) => AppAccountChip(extended: extended),
          sideColumnOnTablet: _tabletSideColumn(sidePaneLocation) || ownPeople,
          sideColumn: ShellSideColumnView(
            location: sidePaneLocation,
            links: sideLinks,
            header: tabletLayout ? null : searchPill,
            fallback: AppSideColumn(
              header: tabletLayout ? null : searchPill,
              // "You might like": `graph` and
              // `follow_suggestions` all on. The card draws nothing until the shared
              // list has rows, so the column is unchanged otherwise.
              sections: [
                // F16 (R8): on Notifications, the follow-requests card (its own
                // `ListFollowRequests(3)`), first in the column. The page's inline
                // row steps aside under the same rule (`followRequestsCardBeside`).
                // A page pushed over Notifications (a profile) hides the card but
                // keeps it mounted, so coming back asks nothing again.
                if (location == AppRouter.notificationsPath &&
                    followRequestsCardAllowed(context))
                  Visibility(
                    visible:
                        (_shellTopLocation(context) ?? location) ==
                        AppRouter.notificationsPath,
                    maintainState: true,
                    child: const FollowRequestsSideCard(),
                  ),
                // Beside the viewer's own Followers and Following too.
                if (ownPeople && followRequestsCardAllowed(context))
                  const FollowRequestsSideCard(),
                // "Your next plans", on Home, under the requests on
                // Notifications and beside the viewer's own profile.
                if ((_showsNextPlans(sidePaneLocation) ||
                        (_isProfileHomeLocation(sidePaneLocation) &&
                            _isOwnProfileLocation(
                              sidePaneLocation,
                              ownHandle,
                              ownIdentity.userId,
                            ))) &&
                    isFeatureEnabled(context, kFeatureBeacons))
                  if (context.read<PlansSession?>() case final session?)
                    NextPlansCard(session: session),
                // Beside a post: plans to join, then (on a desktop) the people
                // of the conversation, lent by the page.
                if (postPage && isFeatureEnabled(context, kFeatureBeacons))
                  if (context.read<PlansSession?>() case final session?)
                    UpcomingPlansCard(session: session),
                // Beside a search its filters, then plans.
                if (sidePaneLocation == AppRouter.searchRoute) ...[
                  const ContextPaneSlot(location: AppRouter.searchRoute),
                  if (isFeatureEnabled(context, kFeatureBeacons))
                    if (context.read<PlansSession?>() case final session?)
                      UpcomingPlansCard(session: session),
                ],
                // Beside Communities the plans of the viewer's own.
                if (sidePaneLocation == AppRouter.communitiesPath)
                  const ContextPaneSlot(location: AppRouter.communitiesPath),
                if (postPage && !tabletLayout)
                  ContextPaneSlot(location: sidePaneLocation),
                // The desktop "Happening nearby" hero, on top of the column on
                // Home and Drafts; draws nothing without an answer.
                if (happeningNearbyOnLocation(sidePaneLocation))
                  const HappeningNearbyCard(),
                // "Talked about today": the top 5 trends; draws nothing unless
                // `search` + `trends` are on and the shared list has rows.
                // Not beside the page that lists them all. Not beside a post, a profile or
                // the viewer's own people either.
                if (exploreEntry &&
                    !postPage &&
                    !ownPeople &&
                    !_isProfileHomeLocation(sidePaneLocation) &&
                    sidePaneLocation != AppRouter.searchRoute &&
                    sidePaneLocation != AppRouter.listsPath &&
                    !sidePaneLocation.startsWith(AppRouter.rankingsPath) &&
                    sidePaneLocation != AppRouter.exploreTrendingPath)
                  WhatsHappeningCard(
                    rows:
                        tabletLayout &&
                            sidePaneLocation != AppRouter.explorePath
                        ? kWhatsHappeningTabletRows
                        : kWhatsHappeningRows,
                  ),
                // The next plan of someone else, then the profile's latest
                // images: the page lends both over its own state, through a
                // slot. Only on a profile, with `posts` on.
                if (isFeatureEnabled(context, kFeaturePosts) &&
                    _isProfileHomeLocation(sidePaneLocation))
                  ContextPaneSlot(
                    location: sidePaneLocation,
                    placeholder: isFeatureEnabled(context, kFeatureProfileTabs)
                        ? const ProfileMediaStripPlaceholder()
                        : const SizedBox.shrink(),
                  ),
                // Beside a board the viewer's own place, beside someone's place
                // the board around them; then plans, which earn points.
                if (sidePaneLocation.startsWith(AppRouter.rankingsPath) &&
                    context.read<RankingsCubit?>() != null) ...[
                  if (_rankedCreator(sidePaneLocation) case final handle?)
                    BoardPeekCard(handle: handle)
                  else
                    const YourPlaceCard(),
                  if (isFeatureEnabled(context, kFeatureBeacons))
                    if (context.read<PlansSession?>() case final session?)
                      UpcomingPlansCard(session: session),
                ],
                // Beside someone else's profile the page lends similar people.
                if ((!tabletLayout || ownPeople) &&
                    !postPage &&
                    !otherProfile &&
                    sidePaneLocation != AppRouter.searchRoute &&
                    sidePaneLocation != AppRouter.listsPath &&
                    sidePaneLocation != AppRouter.communitiesPath &&
                    !sidePaneLocation.startsWith(AppRouter.rankingsPath) &&
                    isFollowSuggestionsEnabled(context))
                  const WhoToFollowCard.beside(),
                // Beside Lists the tabs of Home, then Lists to follow.
                if (isFeatureEnabled(context, kFeatureLists) &&
                    sidePaneLocation == AppRouter.listsPath &&
                    context.read<HomeTabsRepository?>() != null) ...[
                  const HomeTabsCard(),
                  if (isFeatureEnabled(context, kFeatureListFollows))
                    const DiscoverListsCard(),
                ],
              ],
              links: sideLinks,
            ),
          ),
          destinations: destinations,
          onDestinationSelected: select,
          // A failed GetMe behind a cached profile: a non-blocking Retry over
          // every destination, never a hard stop (offline warm start).
          // The tablet pane keeps the top inset (no outer SafeArea): while the
          // banner shows it sits below the inset and the page under it does not
          // pad by the inset again. Elsewhere the inset is already taken (0).
          body: Builder(
            builder: (pane) {
              final inset = refreshFailed
                  ? MediaQuery.paddingOf(pane).top
                  : 0.0;
              return Column(
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: inset),
                    child: const AccountRefreshBanner(),
                  ),
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: pane,
                      removeTop: inset > 0,
                      // Present at every width and in every mode, so the tree
                      // around the shell navigator keeps its shape at 840.
                      child: ConversationsMasterScope(
                        shown: messagesMaster != null && !split,
                        child:
                            masterDetail && location == AppRouter.settingsPath
                            ? SettingsDesktopDetail(
                                categoryId: (uri ?? Uri.parse(location))
                                    .queryParameters[kSettingsCategoryParam],
                              )
                            : child,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The location of the top page inside the shell's navigator (a page pushed
/// over a shell page included; a root page pushed over the shell excluded),
/// or null without a router or a shell match.
String? _shellTopLocation(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return null;
  for (final match
      in router.routerDelegate.currentConfiguration.matches.reversed) {
    if (match is! ShellRouteMatch) continue;
    var leaf = match.matches.last;
    while (leaf is ShellRouteMatch) {
      leaf = leaf.matches.last;
    }
    return leaf.matchedLocation;
  }
  return null;
}

/// The pages that share a wide tablet with the side column. The others keep
/// the whole width.
bool _tabletSideColumn(String location) =>
    _showsNextPlans(location) ||
    location == AppRouter.explorePath ||
    location == AppRouter.searchRoute ||
    location == AppRouter.listsPath ||
    _isListPage(location) ||
    location == AppRouter.communitiesPath ||
    _isCommunityPage(location) ||
    location.startsWith(AppRouter.rankingsPath) ||
    _isPostPage(location) ||
    _isProfileHomeLocation(location);

/// A List (`/lists/:id`) or its people, not Discover.
bool _isListPage(String location) =>
    location != AppRouter.discoverListsPath &&
    switch (_segments(location)) {
      ['lists', _] || ['lists', _, 'members'] => true,
      _ => false,
    };

/// A community (`/communities/:id`), New community and the pages under one.
bool _isCommunityPage(String location) => switch (_segments(location)) {
  ['communities', _] || ['communities', _, _] => true,
  _ => false,
};

/// Where the side column has "Your next plans".
bool _showsNextPlans(String location) =>
    location == AppRouter.homePath || location == AppRouter.notificationsPath;

/// Whose place `/rankings/creator/:handle` is about; null for a board.
String? _rankedCreator(String location) => switch (_segments(location)) {
  ['rankings', 'creator', final handle, ...] => handle,
  _ => null,
};

/// A post's page (not its photo).
bool _isPostPage(String location) => switch (_segments(location)) {
  ['post', _] => true,
  _ => false,
};

List<String> _segments(String location) => [
  for (final s in Uri.parse(location).pathSegments)
    if (s.isNotEmpty) s,
];

/// Whether [location] is under the viewer's own profile (`/profile/{own
/// handle}...` or `/u/{own id}...`). Unknown own handle and id: true, so the
/// tab still lights while the profile loads.
bool _isOwnProfileLocation(
  String location,
  String? ownHandle,
  String? ownUserId,
) {
  final segments = [
    for (final s in Uri.parse(location).pathSegments)
      if (s.isNotEmpty) s,
  ];
  if (segments.length < 2) return true;
  final hasHandle = ownHandle != null && ownHandle.isNotEmpty;
  final hasId = ownUserId != null && ownUserId.isNotEmpty;
  if (!hasHandle && !hasId) return true;
  final key = Uri.decodeComponent(segments[1]);
  return switch (segments.first) {
    'profile' => hasHandle && key.toLowerCase() == ownHandle.toLowerCase(),
    'u' => hasId && key == ownUserId,
    _ => true,
  };
}

/// Whether [location] is a profile page itself (`/profile/:handle` or
/// `/u/:id`, not its Followers / Following): where the desktop side column
/// shows the profile's media strip.
bool _isProfileHomeLocation(String location) {
  final segments = [
    for (final s in Uri.parse(location).pathSegments)
      if (s.isNotEmpty) s,
  ];
  return switch (segments) {
    ['profile', _] || ['u', _] => true,
    _ => false,
  };
}

/// Followers or Following of someone.
bool _isPeopleOfProfile(String location) => switch (_segments(location)) {
  ['profile', _, 'followers' || 'following'] => true,
  _ => false,
};

/// The second key of each page's `g` shortcut ([ShellShortcuts]).
const _goKeys = <_Tab, String>{
  _Tab.home: 'h',
  _Tab.explore: 'e',
  _Tab.plans: 'p',
  _Tab.rankings: 'r',
  _Tab.messages: 'm',
  _Tab.notifications: 'n',
  _Tab.lists: 'l',
  _Tab.communities: 'c',
  _Tab.bookmarks: 's',
  _Tab.profile: 'u',
};

enum _Tab {
  home,
  explore,
  notifications,
  messages,
  bookmarks,
  lists,
  communities,
  plans,
  rankings,
  profile,
  more,
}

class _Destination {
  const _Destination(this.tab, this.destination);
  final _Tab tab;
  final AppNavDestination destination;
}
