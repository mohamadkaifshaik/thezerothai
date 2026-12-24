import 'dart:async';

import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import 'widgets/community_side_boxes.dart';
import '../../../core/widgets/shell/shell_side_column.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../core/share/share_links.dart';
import '../../../shared/widgets/post/menus/post_moderation_control.dart';
import '../../../shared/widgets/post/menus/post_share_menu.dart'
    show showPostShareMenu, targetRectOf;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/display/app_navy_hero.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../lists/data/home_tabs_repository.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show ReportTargetType;
import '../../moderation/domain/reports_feature_flag.dart';
import '../../engagement/domain/engagement_feature_flag.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../../messages/presentation/report_conversation.dart'
    show thankForReport;
import '../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../graph/data/graph_repository.dart'
    show GraphRepository, relationshipChangesOf;
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/data/posts_repository.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../timeline/data/timeline_repository.dart';
import '../../timeline/domain/feed_key.dart';
import '../../timeline/presentation/bloc/timeline_cubit.dart';
import '../../timeline/presentation/bloc/timeline_state.dart';
import '../../timeline/presentation/timeline_feed_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import '../../../gen/dzeroth/communities/v1/communities.pbenum.dart'
    show CommunityStatus;
import '../data/communities_repository.dart';
import '../domain/communities_feature_flag.dart';
import '../domain/community_role.dart';
import 'bloc/community_detail_cubit.dart';
import 'bloc/community_detail_state.dart';
import 'bloc/community_moderation_cubit.dart';
import 'communities_error_messages.dart';
import 'edit_community_screen.dart';
import 'widgets/community_about.dart';
import 'widgets/community_header.dart';
import 'widgets/community_pinned_section.dart';
import 'widgets/community_join_control.dart' show CommunityJoinState;
import '../domain/community_feed_rules.dart';
import 'widgets/community_unavailable_view.dart';
import 'widgets/community_private_view.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_fab.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../beacons/presentation/bloc/community_plans_cubit.dart';
import '../../beacons/presentation/widgets/cards/beacon_row.dart';
import 'widgets/community_plans.dart';

/// The tabs of the page.
enum _Section { posts, plans, about }

/// `/communities/:id`: the navy hero (the List page's design), then Posts,
/// Plans and About tabs.
///
/// - The hero scrolls with the page; the Posts / About bar (Home's tab bar)
///   pins at the top. On a phone Back and the options menu ride on the hero;
///   tablet and desktop have the top bar above it.
/// - The hero's facepile shows up to three of the most recently joined
///   members (one `ListCommunityMembers` page of three, silent on failure).
/// - Posts is the shared [TimelineFeedView] over
///   `TimelineCubit(FeedKey.community(id))` (cache first, `since_token`
///   refreshes, "new posts" pill, `removed_ids`); no polling. About shows the
///   description, the numbered rules and the moderators from the one
///   `GetCommunity` of the open.
/// - Plans is for members, with `beacons` on: the server lists a community's
///   plans to them only. The next one also stands on top of Posts.
/// - Join and Leave are optimistic with a rollback snackbar; Pin / Unpin is
///   one `SetHomeTabs`.
/// - NOT_FOUND from either RPC replaces the screen with "This Community is
///   unavailable"; one text for every cause.
/// - "Post" in the header opens `/compose?community=<id>` with this
///   community preselected, only for a joined, not archived community, a
///   caller who may post (`posts` on) and who is not protected (the server
///   answers PROTECTED_ACCOUNT to a community post). The composer still
///   checks membership against the server's list.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key, required this.communityId});

  final String communityId;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  late final CommunityDetailCubit _detail = CommunityDetailCubit(
    communityId: widget.communityId,
    communities: context.read<CommunitiesRepository>(),
    tabs: context.read<HomeTabsRepository>(),
  );
  late final TimelineCubit _timeline = _createTimeline();

  TimelineCubit _createTimeline() {
    GraphRepository? graph;
    try {
      graph = context.read<GraphRepository>();
    } on ProviderNotFoundException {
      graph = null;
    }
    EngagementCubit? engagement;
    try {
      engagement = context.read<EngagementCubit>();
    } on ProviderNotFoundException {
      engagement = null;
    }
    return TimelineCubit(
      feed: FeedKey.community(widget.communityId),
      timeline: context.read<TimelineRepository>(),
      posts: context.read<PostsRepository>(),
      viewerUserId: context.read<OnboardingBloc>().state.myUserId,
      engagement: engagement,
      relationshipChanges: graph == null ? null : relationshipChangesOf(graph),
    );
  }

  late final CommunityModerationCubit _moderation;

  /// "Remove from Community" for the post menus, only while the server's
  /// `viewer_role` says the caller moderates; null otherwise. The
  /// post leaves the feed at once and comes back if the call fails; other
  /// devices follow at their next refresh (`removed_ids`).
  PostModerationControl? _moderationControl(CommunityDetailState state) {
    final community = state.community;
    if (community == null || !community.role.canModerate) return null;
    return PostModerationControl(
      communityId: widget.communityId,
      communityName: community.name,
      pinnedPostIds: _pinIds,
      onSetPin: _setPin,
      onHide: (postId) async {
        _timeline.hidePostLocally(postId);
        final error = await _moderation.hidePost(postId);
        if (error != null) {
          _timeline.showPostAgain(postId);
          throw error;
        }
        // The server unpins a hidden post in the same write.
        if (mounted && _pinIds.contains(postId)) {
          setState(() {
            _pinIds = [
              for (final id in _pinIds)
                if (id != postId) id,
            ];
            _pinned = [
              for (final v in _pinned)
                if (v.post.postId != postId) v,
            ];
          });
        }
      },
      onRestore: (postId) async {
        final error = await _moderation.restorePost(postId);
        if (error != null) throw error;
        _timeline.showPostAgain(postId);
      },
    );
  }

  /// The pinned section (`GetCommunityTimelineResponse.pinned` of the newest
  /// first load or refresh) and the pin order the menus read.
  late final TimelineRepository _timelineRepository = context
      .read<TimelineRepository>();
  List<posts_pb.PostView> _pinned = const [];
  List<String> _pinIds = const [];
  StreamSubscription<String>? _pinsSub;

  void _readPins() {
    final pins =
        _timelineRepository.communityPins(widget.communityId) ?? const [];
    setState(() {
      _pinned = pins;
      _pinIds = [for (final v in pins) v.post.postId];
    });
  }

  /// Pin or unpin through the moderation cubit. On success the post moves
  /// between the feed and the pinned section at once, and a refresh brings
  /// the server's filtered pinned list; a failure throws for the menu's
  /// snackbar and changes nothing.
  Future<void> _setPin(String postId, bool pinned) async {
    final r = await _moderation.setPin(postId, pinned: pinned);
    final error = r.error;
    if (error != null) throw error;
    if (!mounted) return;
    setState(() => _pinIds = r.pins ?? _pinIds);
    if (pinned) {
      _timeline.hidePostLocally(postId);
    } else {
      setState(
        () => _pinned = [
          for (final v in _pinned)
            if (v.post.postId != postId) v,
        ],
      );
      _timeline.showPostAgain(postId);
    }
    unawaited(_timeline.refresh());
  }

  _Section _section = _Section.posts;

  /// The community's plans; null until the viewer is known to be a member
  /// and while plans are off.
  CommunityPlansCubit? _plans;

  /// Starts or drops [_plans] as the viewer joins and leaves.
  void _checkPlans() {
    final wanted =
        (_detail.state.community?.role.isMember ?? false) &&
        featureEnabledSnapshot(context, kFeatureBeacons);
    if (wanted == (_plans != null)) return;
    final repository = context.read<BeaconsRepository?>();
    if (wanted && repository == null) return;
    setState(() {
      unawaited(_plans?.close());
      _plans = wanted
          ? (CommunityPlansCubit(repository!, widget.communityId)..load())
          : null;
      if (!wanted && _section == _Section.plans) _section = _Section.posts;
    });
  }

  /// Opens a page of a plan and reads the plans again: it may have changed.
  Future<void> _openPlans(String path) async {
    await context.push(path);
    if (mounted) unawaited(_plans?.load());
  }

  void _newPlan() => unawaited(
    _openPlans(AppRouter.communityPlanNewPath(widget.communityId)),
  );

  void _openPlan(beacons.BeaconView view) =>
      unawaited(_openPlans(AppRouter.planPath(view.beacon.beaconId)));

  @override
  void initState() {
    super.initState();
    _moderation = CommunityModerationCubit(
      communityId: widget.communityId,
      communities: context.read<CommunitiesRepository>(),
    );
    _detail.load().then((_) => _detail.loadRecentMembers());
    _pinned = _timelineRepository.communityPins(widget.communityId) ?? const [];
    _pinIds = [for (final v in _pinned) v.post.postId];
    _pinsSub = _timelineRepository.communityPinsChanged
        ?.where((id) => id == widget.communityId)
        .listen((_) {
          if (mounted) _readPins();
        });
    _timeline.load();
  }

  @override
  void dispose() {
    _sideColumn.dispose();
    unawaited(_plans?.close());
    unawaited(_pinsSub?.cancel());
    _moderation.close();
    _timeline.close();
    _detail.close();
    super.dispose();
  }

  void _openModerationLog() {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    context.push(
      phone
          ? AppRouter.communityMembersPath(widget.communityId, showLog: true)
          : AppRouter.communityModerationLogPath(widget.communityId),
    );
  }

  void _openHiddenPosts() =>
      context.push(AppRouter.communityHiddenPostsPath(widget.communityId));

  /// Opens the posts waiting for approval; back here, the feed reloads so an
  /// approved post shows.
  Future<void> _openPendingPosts() async {
    await context.push(AppRouter.communityPendingPostsPath(widget.communityId));
    if (mounted) unawaited(_timeline.reloadFromServer());
  }

  /// Opens the join requests; back here, the header is read again so the
  /// pending count follows the answers.
  Future<void> _openRequests() async {
    await context.push(AppRouter.communityRequestsPath(widget.communityId));
    if (mounted) unawaited(_detail.load());
  }

  /// The "Post" entry: the header's own rule plus the caller's flags.
  bool _canCompose(
    CommunityDetailState state, {
    required bool postsEnabled,
    required bool isPrivate,
  }) {
    return CommunityHeader.communityComposeAllowed(state) &&
        postsEnabled &&
        !isPrivate;
  }

  void _composeHere() =>
      context.push(AppRouter.composeCommunityPath(widget.communityId));

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communitiesPath);
    }
  }

  /// The viewer role the feed was last read again for, so a server that
  /// stamps rows differently than expected cannot cause a reload loop.
  pb.CommunityRole? _reloadedForRole;

  /// Reads the feed again from page one when its rows were stamped for
  /// another standing than the viewer has now (joined or left since, here or
  /// on another screen): otherwise "Only members can reply" would stay on a
  /// member's feed, or a leaver could still try to reply.
  void _checkReplyStamps() {
    final community = _detail.state.community;
    if (community == null || _detail.state.joinBusy) return;
    if (_timeline.state.refreshing) return;
    if (_reloadedForRole == community.viewerRole) return;
    final views = [
      for (final entry in _timeline.state.entries)
        if (entry.postView != null) entry.postView!,
    ];
    if (!communityFeedRepliesStale(views, community)) return;
    _reloadedForRole = community.viewerRole;
    unawaited(_timeline.reloadFromServer());
  }

  /// Pull-to-refresh on About: a failure keeps what is shown and says so.
  Future<void> _refreshAbout() async {
    final error = await _detail.load();
    if (error != null && mounted) showAppSnack(context, communitiesErrorMessage(error));
  }

  Future<void> _join() async {
    final error = await _detail.join();
    if (!mounted) return;
    if (error != null) return showAppSnack(context, communitiesErrorMessage(error));
    if (_detail.state.community?.role == CommunityRole.requested) {
      showAppSnack(context, "Request sent. We'll let you know when it's approved.");
    }
  }

  Future<void> _leave() async {
    final name = _detail.state.community?.name ?? 'this Community';
    final withdraw = _detail.state.community?.role == CommunityRole.requested;
    final confirmed = await showAppAlertConfirm(context, title: withdraw ? 'Withdraw your request to join $name?' : 'Leave $name?', message: withdraw
              ? 'You can ask again later.'
              : 'Its posts will stop showing up in your Communities.', confirmLabel: withdraw ? 'Withdraw' : 'Leave', destructive: true, );
    if (!confirmed || !mounted) return;
    final error = await _detail.leave();
    if (error != null && mounted) showAppSnack(context, communitiesErrorMessage(error));
  }

  /// The shared report sheet with the Community target. The owner is
  /// refused by the server (VALIDATION `target_id`), so the entry is hidden
  /// for them; NOT_FOUND shows [kReportCommunityNotFound] in the sheet.
  Future<void> _report() async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await showReportSheet(
      context,
      targetType: ReportTargetType.REPORT_TARGET_TYPE_COMMUNITY,
      targetId: widget.communityId,
      subject: _detail.state.community?.name ?? 'this Community',
      notFoundMessage: kReportCommunityNotFound,
    );
    thankForReport(messenger, outcome);
  }

  /// The owner's Edit community form (`/communities/:id/edit`), handed the
  /// header and rules it already has. A saved edit reloads the header, rules
  /// and moderators.
  Future<void> _edit() async {
    final community = _detail.state.community;
    if (community == null) return;
    final saved = await context.push<pb.Community>(
      AppRouter.communityEditPath(widget.communityId),
      extra: EditCommunityArgs(
        community: community,
        rules: _detail.state.rules,
      ),
    );
    if (saved != null && mounted) await _detail.load();
  }

  /// Whether the Edit entry is offered: the owner of a community that is
  /// not archived (the server refuses anyone else and an archived one).
  bool _canEdit(CommunityDetailState state) {
    final community = state.community;
    return community != null &&
        community.role.isOwner &&
        community.status != CommunityStatus.COMMUNITY_STATUS_ARCHIVED;
  }

  /// The options button, so the wide share menu and the iPad / macOS
  /// share popover anchor on it.
  final _menuKey = GlobalKey();

  /// "Share Community": Copy link and, where the device has one, the native
  /// share sheet, for the link `<origin>/communities/<id>` and nothing else.
  /// Offered only where the app has a share origin ([ShareLinksScope]).
  void _share() {
    final links = ShareLinksScope.maybeOf(context);
    if (links == null) return;
    final anchorContext = _menuKey.currentContext ?? context;
    unawaited(
      showPostShareMenu(
        context,
        url: links.communityUrl(widget.communityId),
        nativeShare: links.nativeShare,
        anchor: targetRectOf(anchorContext),
        title: 'Share Community',
      ),
    );
  }

  Future<void> _togglePin() async {
    final error = await _detail.togglePin();
    if (error != null && mounted) showAppSnack(context, communitiesErrorMessage(error));
  }

  Widget _withPlans(
    BuildContext context,
    Widget Function(BuildContext context, CommunityPlansState?) builder,
  ) =>
      switch (_plans) {
        final cubit? => BlocBuilder<CommunityPlansCubit, CommunityPlansState>(
          bloc: cubit,
          builder: builder,
        ),
        null => builder(context, null),
      };

  /// The desktop Community mock's Rules and Moderators boxes, in the shell's
  /// side column.
  final _sideColumn = ShellSideColumnLease();

  @override
  Widget build(BuildContext context) {
    _sideColumn.set(
      context,
      active: true,
      builder: (_) => CommunitySideBoxes(detail: _detail),
    );
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final viewerUserId = context.select(
      (OnboardingBloc bloc) => bloc.state.myUserId,
    );
    _timeline.viewerUserId = viewerUserId;
    return MultiBlocProvider(
      providers: [
        BlocProvider<TimelineCubit>.value(value: _timeline),
        BlocProvider<CommunityDetailCubit>.value(value: _detail),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<TimelineCubit, TimelineState>(
            listenWhen: (before, after) =>
                after.unavailable && !before.unavailable,
            listener: (context, _) => _detail.markUnavailable(),
          ),
          BlocListener<TimelineCubit, TimelineState>(
            listenWhen: (before, after) =>
                !identical(before.entries, after.entries) ||
                before.refreshing != after.refreshing,
            listener: (context, _) => _checkReplyStamps(),
          ),
          BlocListener<CommunityDetailCubit, CommunityDetailState>(
            listenWhen: (before, after) =>
                before.community?.viewerRole != after.community?.viewerRole,
            listener: (context, _) => _checkPlans(),
          ),
          // A private community's feed was refused until the viewer became
          // a member (an approval seen on a refresh): read it again.
          BlocListener<CommunityDetailCubit, CommunityDetailState>(
            listenWhen: (before, after) =>
                (after.community?.isPrivate ?? false) &&
                !(before.community?.role.isMember ?? false) &&
                (after.community?.role.isMember ?? false),
            listener: (context, _) => unawaited(_timeline.reloadFromServer()),
          ),
          BlocListener<CommunityDetailCubit, CommunityDetailState>(
            listenWhen: (before, after) =>
                before.community?.viewerRole != after.community?.viewerRole ||
                before.community?.status != after.community?.status ||
                before.joinBusy != after.joinBusy,
            listener: (context, _) => _checkReplyStamps(),
          ),
        ],
        // The phone's floating button posts into this community, or makes a
        // plan for it on the Plans tab.
        child: Builder(
          builder: (context) {
            final postsEnabled = isFeatureEnabled(context, kFeaturePosts);
            final isPrivate = context.select(
              (OnboardingBloc b) => b.state.profile?.isPrivate ?? false,
            );
            return BlocSelector<
              CommunityDetailCubit,
              CommunityDetailState,
              ({bool canCompose, String name})
            >(
              selector: (state) => (
                canCompose: _canCompose(
                  state,
                  postsEnabled: postsEnabled,
                  isPrivate: isPrivate,
                ),
                name: state.community?.name ?? 'this Community',
              ),
              builder: (context, fab) => ShellFab(
            action: _section == _Section.plans
                ? ShellFabAction(
                    tooltip: 'New plan',
                    icon: Icons.add,
                    dzIcon: DzIcons.planAdd,
                    dzIconSize: 26,
                    onPressed: _newPlan,
                  )
                : fab.canCompose
                ? ShellFabAction(
                    tooltip: 'Post in ${fab.name}',
                    icon: Icons.edit_outlined,
                    onPressed: _composeHere,
                  )
                : null,
            child: Scaffold(
              body: SafeArea(
                // The floating bar overlays the page: the scroll view runs
                // behind it and ends with the bar's inset.
                bottom: false,
                child: BlocBuilder<CommunityDetailCubit, CommunityDetailState>(
                  builder: (context, state) => _withPlans(context, (context, plans) {
                    if (state.status == CommunityDetailStatus.unavailable) {
                      return SafeArea(
                        bottom: false,
                        child: AppMainColumn(
                          child: Column(
                            children: [
                              AppBackHeader(title: 'Community', onBack: _back),
                              Expanded(
                                child: Center(
                                  child: SingleChildScrollView(
                                    child: CommunityUnavailableView(
                                      onUnpin: state.pinned ? _togglePin : null,
                                      busy: state.pinBusy,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    if (state.status == CommunityDetailStatus.error &&
                        state.community == null &&
                        state.error != null) {
                      return SafeArea(
                        bottom: false,
                        child: AppMainColumn(
                          child: Column(
                            children: [
                              AppBackHeader(title: 'Community', onBack: _back),
                              Expanded(
                                child: Center(
                                  child: SingleChildScrollView(
                                    child: AppErrorView(
                                      error: state.error!,
                                      onRetry: () {
                                        _detail.load();
                                        _timeline.load();
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    // Both flags, and a role from `viewer_role` that is not the
                    // owner (the server answers VALIDATION to the owner).
                    final showReport =
                        isFeatureEnabled(context, kFeatureReports) &&
                        isFeatureEnabled(context, kFeatureCommunities) &&
                        state.community != null &&
                        !state.community!.role.isOwner;
                    // The options menu, as the List page's: the white glyph on
                    // the phone hero, a plain icon in the tablet and desktop
                    // bar. On a phone it also holds Pin, as the List's does.
                    final canEdit = _canEdit(state);
                    final community = state.community;
                    final canModerate = community?.role.canModerate == true;
                    // The phone's menu holds the log; the wide hero shows it.
                    final logInMenu = canModerate && !wide;
                    // A private community's waiting requests (the server
                    // sends the count to its owner and moderators only).
                    final pending = community != null && community.isPrivate
                        ? community.pendingRequestCount.toInt()
                        : null;
                    // Post approval on: the review queue (owner and mods).
                    final reviewInMenu =
                        canModerate &&
                        community != null &&
                        community.postApprovalOn;
                    final composeInMenu =
                        !wide &&
                        !shellFabCovers(context) &&
                        _canCompose(
                          state,
                          postsEnabled: postsEnabled,
                          isPrivate: isPrivate,
                        );
                    final banned =
                        CommunityHeader.joinStateOf(state) ==
                        CommunityJoinState.banned;
                    final pinInMenu = !wide && community != null && !banned;
                    final shareInMenu =
                        community != null &&
                        ShareLinksScope.maybeOf(context) != null;
                    final menu =
                        showReport ||
                            shareInMenu ||
                            canEdit ||
                            canModerate ||
                            logInMenu ||
                            composeInMenu ||
                            pinInMenu
                        ? PopupMenuButton<VoidCallback>(
                            key: _menuKey,
                            tooltip: 'Community options',
                            icon: wide
                                ? const Icon(Icons.more_horiz)
                                : kNavyHeroMoreIcon,
                            style: wide ? null : kNavyHeroIconStyle,
                            onSelected: (action) => action(),
                            itemBuilder: (context) => [
                              if (composeInMenu)
                                PopupMenuItem(
                                  value: _composeHere,
                                  child: const AppMenuItemRow(
                                    icon: Icons.edit_outlined,
                                    label: 'Post',
                                  ),
                                ),
                              if (shareInMenu)
                                PopupMenuItem(
                                  value: _share,
                                  child: const AppMenuItemRow(
                                    icon: Icons.ios_share,
                                    label: 'Share Community',
                                  ),
                                ),
                              if (canEdit)
                                PopupMenuItem(
                                  value: _edit,
                                  child: const AppMenuItemRow(
                                    icon: Icons.edit_note_outlined,
                                    label: 'Edit community',
                                  ),
                                ),
                              if (logInMenu)
                                PopupMenuItem(
                                  value: _openModerationLog,
                                  child: const AppMenuItemRow(
                                    icon: Icons.shield_outlined,
                                    label: 'Moderation log',
                                  ),
                                ),
                              if (canModerate && pending != null)
                                PopupMenuItem(
                                  value: _openRequests,
                                  child: AppMenuItemRow(
                                    icon: Icons.how_to_reg_outlined,
                                    label: pending > 0
                                        ? 'Join requests ($pending)'
                                        : 'Join requests',
                                  ),
                                ),
                              if (reviewInMenu)
                                PopupMenuItem(
                                  value: _openPendingPosts,
                                  child: const AppMenuItemRow(
                                    icon: Icons.fact_check_outlined,
                                    label: 'Posts to review',
                                  ),
                                ),
                              if (canModerate)
                                PopupMenuItem(
                                  value: _openHiddenPosts,
                                  child: const AppMenuItemRow(
                                    icon: Icons.visibility_off_outlined,
                                    label: 'Hidden posts',
                                  ),
                                ),
                              if (pinInMenu)
                                PopupMenuItem(
                                  value: _togglePin,
                                  enabled:
                                      !state.pinBusy &&
                                      (state.pinned ||
                                          (!state.pinFull &&
                                              !state.pinWriteUnavailable)),
                                  child: AppMenuItemRow(
                                    icon: state.pinned
                                        ? Icons.push_pin
                                        : Icons.push_pin_outlined,
                                    label: state.pinned
                                        ? 'Unpin from Home'
                                        : 'Pin to Home',
                                  ),
                                ),
                              if (showReport)
                                PopupMenuItem(
                                  value: _report,
                                  child: const AppMenuItemRow(
                                    icon: Icons.flag_outlined,
                                    label: 'Report Community',
                                  ),
                                ),
                            ],
                          )
                        : null;
                    const tabStyle = AppTabBarStyle.zExplore;
                    final sections = [
                      _Section.posts,
                      if (plans != null) _Section.plans,
                      _Section.about,
                    ];
                    final headerSlivers = <Widget>[
                      if (wide)
                        SliverToBoxAdapter(
                          child: AppBackHeader(title: 'Community', onBack: _back, actions: [?menu],),
                        ),
                      SliverToBoxAdapter(
                        child: CommunityHeader(
                          state: state,
                          wide: wide,
                          onBack: wide ? null : _back,
                          menu: wide ? null : menu,
                          onCompose: _canCompose(
                            state,
                            postsEnabled: postsEnabled,
                            isPrivate: isPrivate,
                          )
                              ? _composeHere
                              : null,
                          onEdit: canEdit ? _edit : null,
                          onModerationLog: wide && canModerate
                              ? _openModerationLog
                              : null,
                          onMembers: () => context.push(
                            AppRouter.communityMembersPath(widget.communityId),
                          ),
                          onJoin: _join,
                          onLeave: _leave,
                          onTogglePin: _togglePin,
                          onRetry: _detail.load,
                        ),
                      ),
                      // Home's tab bar, pinned at the top once the hero has
                      // scrolled away.
                      if (canModerate && pending != null && pending > 0)
                        SliverToBoxAdapter(
                          child: CommunityRequestsBanner(
                            count: pending,
                            onReview: _openRequests,
                          ),
                        ),
                      AppPinnedTabBarSliver(
                        style: tabStyle,
                        child: AppTabBar(
                          autoWidth: true,
                          style: tabStyle,
                          tabs: [
                            for (final section in sections)
                              AppTab(
                                label: switch (section) {
                                  _Section.posts => 'Posts',
                                  _Section.plans => switch (plans?.count) {
                                    final count? => 'Plans, $count',
                                    null => 'Plans',
                                  },
                                  _Section.about => 'About',
                                },
                              ),
                          ],
                          selectedIndex: sections.indexOf(_section),
                          semanticLabel: 'Community sections',
                          onChanged: (i) =>
                              setState(() => _section = sections[i]),
                        ),
                      ),
                    ];
                    final Widget page;
                    if (_section != _Section.posts) {
                      final onPlans = _section == _Section.plans && plans != null;
                      page = AppMainColumn(
                        // On the tablet layout the scroll view spans the pane,
                        // as on the Posts tab (`TimelineFeedView`): a drag, a
                        // wheel or the scrollbar beside the column reach it,
                        // and the header's divider and the tab hairline reach
                        // the pane's edges. Its slivers keep to the column.
                        // Elsewhere this is today's column.
                        scrollsAcrossPane: true,
                        child: Builder(
                          builder: (context) {
                            final inset = AppMainColumnBleed.of(context);
                            // The pinned tab bar keeps to the column itself.
                            Widget centred(Widget sliver) =>
                                sliver is PaneWideSliver
                                ? sliver
                                : SliverPadding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: inset,
                                    ),
                                    sliver: AppMainColumnBleed(
                                      bleed: inset,
                                      child: sliver,
                                    ),
                                  );
                            return RefreshIndicator(
                              onRefresh: onPlans
                                  ? () async => _plans?.load()
                                  : _refreshAbout,
                              child: ScrollPrefetchListener(
                                enabled:
                                    onPlans &&
                                    plans.hasMore &&
                                    !plans.loadingMore,
                                onPrefetch: () =>
                                    unawaited(_plans?.loadMore()),
                                child: CustomScrollView(
                                slivers: [
                                  for (final sliver in [
                                    ...headerSlivers,
                                    if (onPlans)
                                      ...communityPlansSlivers(
                                        state: plans,
                                        communityName:
                                            community?.name ?? 'this community',
                                        onOpen: _openPlan,
                                        onRetry: () =>
                                            unawaited(_plans?.load()),
                                        onLoadMore: () =>
                                            unawaited(_plans?.loadMore()),
                                        onNewPlan: _newPlan,
                                      )
                                    else
                                      ...communityAboutSlivers(context, state),
                                  ])
                                    centred(sliver),
                                  const ShellBottomInsetSliver(),
                                ],
                              ),
                              ),
                            );
                          },
                        ),
                      );
                    } else if (community != null &&
                        community.isPrivate &&
                        !community.role.isMember) {
                      // The server sends a private community's posts to its
                      // members only: say so instead of an empty feed.
                      page = AppMainColumn(
                        child: CustomScrollView(
                          slivers: [
                            ...headerSlivers,
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child: CommunityPrivateView(
                                  join: CommunityHeader.joinStateOf(state),
                                  onRequest: _join,
                                  busy: state.joinBusy,
                                ),
                              ),
                            ),
                            const ShellBottomInsetSliver(),
                          ],
                        ),
                      );
                    } else {
                      final empty = CommunityEmptyFeed.of(
                        community,
                        banned: banned,
                        canCompose: _canCompose(
                          state,
                          postsEnabled: postsEnabled,
                          isPrivate: isPrivate,
                        ),
                      );
                      page = TimelineFeedView(
                        viewerUserId: viewerUserId,
                        emptyTitle: empty.title,
                        emptySubtitle: empty.subtitle,
                        emptyAction: switch (empty.action) {
                          CommunityEmptyAction.join => AppPillButton(
                            label: 'Join Community',
                            compact: true,
                            onPressed: state.joinBusy ? null : _join,
                          ),
                          CommunityEmptyAction.post => AppPillButton(
                            label: 'Write the first post',
                            compact: true,
                            onPressed: _composeHere,
                          ),
                          CommunityEmptyAction.none => null,
                        },
                        fillViewport: true,
                        showPending: false,
                        // Under the pinned tab bar.
                        newPostsPillTop:
                            AppTabBar.heightFor(context, style: tabStyle) +
                            AppSpacing.sm,
                        unavailableView: const CommunityUnavailableView(),
                        headerSlivers: [
                          ...headerSlivers,
                          if (plans?.views.firstOrNull case final next?)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: BeaconRow(
                                  view: next,
                                  scope: community?.name,
                                  onTap: () => _openPlan(next),
                                  onJoined: () => unawaited(_plans?.load()),
                                ),
                              ),
                            ),
                          if (_pinned.isNotEmpty)
                            SliverToBoxAdapter(
                              child: CommunityPinnedSection(
                                posts: _pinned,
                                viewerUserId: viewerUserId,
                                graphEnabled: isFeatureEnabled(
                                  context,
                                  kFeatureGraph,
                                ),
                                reportsEnabled: isFeatureEnabled(
                                  context,
                                  kFeatureReports,
                                ),
                                engagementEnabled: isFeatureEnabled(
                                  context,
                                  kFeatureEngagement,
                                ),
                                moderationControl: _moderationControl(state),
                              ),
                            ),
                        ],
                        moderationControl: _moderationControl(state),
                      );
                    }
                    return page;
                  }),
                ),
              ),
            ),
          ),
            );
          },
        ),
      ),
    );
  }
}
