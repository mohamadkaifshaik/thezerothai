import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../icons/dz_icons.dart';

import '../../features/beacons/presentation/bloc/plans_session.dart';
import '../../features/engagement/domain/bookmarks_feature_flag.dart';
import '../../features/engagement/presentation/saved_copy.dart';
import '../../features/communities/domain/communities_feature_flag.dart';
import '../../features/lists/domain/lists_feature_flag.dart';
import '../../features/messages/domain/messages_list_detail.dart';
import '../../features/messages/domain/messaging_feature_flag.dart';
import '../../features/messages/presentation/bloc/conversations_session.dart';
import '../../features/messages/presentation/bloc/messages_badge_cubit.dart';
import '../../features/messages/presentation/messages_list_detail.dart';
import '../../features/notifications/domain/notifications_feature_flag.dart';
import '../../features/notifications/presentation/bloc/unread_badge_cubit.dart';
import '../../features/account/presentation/widgets/account_restricted_view.dart';
import '../../features/auth/presentation/bloc/auth_bloc.dart';
import '../../features/auth/presentation/bloc/auth_state.dart';
import '../../features/auth/presentation/widgets/sign_in_method_unconfirmed_view.dart';
import '../../features/auth/presentation/widgets/verify_email_view.dart';
import '../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../features/onboarding/presentation/bloc/onboarding_state.dart';
import '../../features/onboarding/presentation/widgets/account_refresh_banner.dart';
import '../../features/posts/domain/posts_feature_flag.dart';
import '../../features/rankings/domain/rankings_feature_flag.dart';
import '../../features/search/domain/search_feature_flags.dart';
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
import '../theme/app_theme.dart';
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
import 'shell_side_boxes.dart';

/// The Plans pages with a side of their own: the list, and a plan.
final _planPagesWithASide = RegExp(r'^/plans(?:/(?!new$|mine$)[^/]+)?$');

/// The desktop pages that take the side column's room themselves: Plans (the
/// area and the next plans), a plan (how to join it),
/// Creator Studio and the moderators' queue beside its case. An article has the
/// page to itself, and its author's library stands beside it.
bool _fillsSideColumn(String location) =>
    _planPagesWithASide.hasMatch(location) ||
    location == AppRouter.creatorStudioPath ||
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
    // Home, Explore, Plans, Messages, Notifications are the primaries
    // (ADR-0034); Rankings, Communities, Lists, Saved, Profile, More follow
    // as secondary.
    const rail = AppNavGroup.rail;
    const inMore = AppNavGroup.more;
    return [
      const _Destination(
        _Tab.home,
        AppNavDestination(
          icon: DzIcons.home,
          label: 'Home',
          fillWhenSelected: true,
        ),
      ),
      if (explore)
        const _Destination(
          _Tab.explore,
          AppNavDestination(icon: DzIcons.search, label: 'Explore'),
        ),
      if (plans)
        const _Destination(
          _Tab.plans,
          AppNavDestination(icon: DzIcons.plans, label: 'Plans'),
        ),
      if (messages)
        const _Destination(
          _Tab.messages,
          AppNavDestination(
            icon: DzIcons.mail,
            label: 'Messages',
            barLast: true,
          ),
        ),
      if (notifications)
        const _Destination(
          _Tab.notifications,
          AppNavDestination(
            icon: DzIcons.bell,
            label: 'Notifications',
            shortLabel: 'Alerts',
            fillWhenSelected: true,
          ),
        ),
      if (rankings)
        const _Destination(
          _Tab.rankings,
          AppNavDestination(
            icon: DzIcons.trophy,
            label: 'Rankings',
            group: rail,
          ),
        ),
      if (communities)
        const _Destination(
          _Tab.communities,
          AppNavDestination(
            icon: DzIcons.people,
            fillWhenSelected: true,
            label: 'Communities',
            group: inMore,
          ),
        ),
      if (lists)
        const _Destination(
          _Tab.lists,
          AppNavDestination(icon: DzIcons.list, label: 'Lists', group: inMore),
        ),
      if (bookmarks)
        const _Destination(
          _Tab.bookmarks,
          AppNavDestination(
            icon: DzIcons.save,
            fillWhenSelected: true,
            label: kSavedTitle,
            group: inMore,
          ),
        ),
      const _Destination(
        _Tab.profile,
        AppNavDestination(
          icon: DzIcons.person,
          label: 'Profile',
          fillWhenSelected: true,
          group: inMore,
        ),
      ),
      // Rail only: the menu of the shell entries (Creator Studio, Premium, ...).
      // It opens a menu at the item and never navigates; below 600dp the
      // drawer carries those entries.
      if (onMore != null)
        _Destination(
          _Tab.more,
          AppNavDestination(
            icon: DzIcons.more,
            label: 'More',
            semanticsLabel: 'More, menu',
            group: rail,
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
        location == AppRouter.fullStoryPath ||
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
              icon: DzIcons.compose,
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
      rankings: isFeatureEnabled(context, kFeatureRankings),
      // On a tablet More also opens the destinations of its group;
      // `AppNavRail` hides it when it has no row.
      onMore: moreHasOwnRows || tabletLayout
          ? (anchor) => AppMoreMenu.show(anchor, entries: shellEntries)
          : null,
    );
    final selected = _selectedTab(
      ownHandle: ownHandle,
      ownUserId: ownIdentity.userId,
    );
    // Null too for a page whose destination is not here (a link to a board
    // while `rankings` is off).
    final at = tabs.indexWhere((t) => t.tab == selected);
    final selectedIndex = at < 0 ? null : at;
    final destinations = [
      for (final t in tabs)
        if (t.tab == _Tab.notifications && unread > 0)
          t.destination.withBadge(
            unreadBadgeLabel(unread),
            '${unreadBadgeLabel(unread)} unread',
          )
        else if (t.tab == _Tab.messages && unreadMessages > 0)
          t.destination.withBadge(
            unreadBadgeLabel(unreadMessages),
            unreadMessages == 1
                ? '1 unread conversation'
                : '${unreadBadgeLabel(unreadMessages)} unread conversations',
          )
        else
          t.destination,
    ];

    // A community's page and its Home tab post there.
    void openCompose() {
      final page = ShellFabScope.maybeOf(context)
          ?.actionAt(_shellTopLocation(context) ?? location);
      if (page != null && identical(page.icon, DzIcons.compose)) {
        page.onPressed();
      } else {
        unawaited(context.push(AppRouter.composePath));
      }
    }

    // Settings is master-detail from 1200dp (the list beside the open page),
    // On the tablet layout it is list-detail from
    // 840dp (band B): the categories beside the category or leaf page, which
    // the route draws itself (`SettingsScreen`), so the shell navigator is
    // never swapped out. The scaffold and `SettingsScreen` take the same
    // 840 / 1200 decisions from the same flags and width.
    final onSettings = location.startsWith(AppRouter.settingsPath);
    final masterDetail = onSettings && band == ShellBand.desktop;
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
    final sidePage = ShellSidePage.at(
      sidePaneLocation,
      own: _isOwnProfileLocation(
        sidePaneLocation,
        ownHandle,
        ownIdentity.userId,
      ),
    );
    final sideLinks = [
      if (sidePage.links(desktop: !tabletLayout)) ...[
        AppSideLink(
          label: 'Settings',
          onTap: () => context.go(AppRouter.settingsPath),
        ),
        AppSideLink(
          label: 'Privacy Policy',
          onTap: () => launchPrivacyPolicy(context),
        ),
        AppSideLink(label: 'Terms', onTap: () => launchTerms(context)),
        AppSideLink(label: 'Help', onTap: () => launchHelpPage(context)),
      ],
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
          // The tablet rail's More starts with Communities, Lists, Saved and
          // Profile: they open as from the desktop's.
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
          masterPaneWidth: messagesMaster != null
              ? AppSize.listPane
              : tabletLayout
              ? AppSize.settingsPane
              : AppSize.settingsPaneDesktop,
          masterPane: masterDetail
              // The desktop mock: the categories beside the open one (Your
              // account when none is chosen) or its leaf page.
              ? SettingsCategoriesPane(
                  selected:
                      settingsCategoryForUri(uri ?? Uri.parse(location)) ??
                      (location == AppRouter.settingsPath
                          ? SettingsCategory.account
                          : null),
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
          create: selected == _Tab.plans
              ? ShellFabAction(
                  tooltip: 'New plan',
                  icon: DzIcons.plus,
                  onPressed: () => unawaited(_newPlan(context)),
                )
              : canCompose
              ? ShellFabAction(
                  tooltip: 'New post',
                  icon: DzIcons.compose,
                  onPressed: openCompose,
                )
              : null,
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
          sideColumnOnTablet:
              !_fillsSideColumn(sidePaneLocation) &&
              !sidePaneLocation.startsWith(AppRouter.messagesPath) &&
              !sidePaneLocation.startsWith(AppRouter.settingsPath),
          sideColumn: ShellSideColumnView(
            location: sidePaneLocation,
            links: sideLinks,
            fallback: AppSideColumn(
              sections: shellSideBoxes(
                context,
                page: sidePage,
                location: sidePaneLocation,
                under: location,
                desktop: !tabletLayout,
              ),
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

/// Opens New plan; the plans are read again on return, so a plan made there
/// shows.
Future<void> _newPlan(BuildContext context) async {
  final session = context.read<PlansSession?>();
  await context.push(AppRouter.planNewPath);
  if (session == null) return;
  unawaited(session.yourPlans.refresh());
  await session.list.load();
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
  final key = segments[1]; // [Uri.pathSegments] are decoded
  return switch (segments.first) {
    'profile' => hasHandle && key.toLowerCase() == ownHandle.toLowerCase(),
    'u' => hasId && key == ownUserId,
    _ => true,
  };
}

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
