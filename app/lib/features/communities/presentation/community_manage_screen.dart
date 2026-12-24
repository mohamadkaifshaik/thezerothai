import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/widgets/shell/context_pane.dart';
import '../../../core/widgets/shell/shell_side_column.dart'
    show ShellSideColumnLease;
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/app_tab_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/user/user_list_skeleton.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/communities_repository.dart';
import '../domain/community_role.dart';
import 'bloc/community_pending_posts_cubit.dart';
import 'bloc/community_requests_cubit.dart';
import 'communities_error_messages.dart';
import 'manage/hidden_tab.dart';
import 'manage/log_tab.dart';
import 'manage/members_tab.dart';
import 'manage/requests_tab.dart';
import 'manage/review_tab.dart';
import 'widgets/community_side_boxes.dart';
import 'widgets/community_unavailable_view.dart';

/// The tabs of Manage.
enum ManageTab { requests, review, hidden, members, log }

/// "3", or "20+" when there are more pages than the first.
String waitingLabel(int shown, {required bool more}) =>
    '$shown${more ? '+' : ''}';

/// `/communities/:id/members` and the moderators' pages under it: one page,
/// Manage, that opens on the tab of its route.
///
/// - Requests (a private community) and Posts to review (with post approval)
///   say how many wait; both also stand beside the page, over the moderators
///   and the rules.
/// - Each list is asked for when its tab is first shown, except the two that
///   are counted, and keeps its place while others are shown.
/// - Someone who does not moderate gets the members alone; on a moderators'
///   route the sentence that says so, with no call.
/// - The viewer's role and everything about the community is one
///   `GetCommunity`, read again when a role changes.
class CommunityManageScreen extends StatefulWidget {
  const CommunityManageScreen({
    super.key,
    required this.communityId,
    required this.tab,
    this.now,
  });

  final String communityId;
  final ManageTab tab;

  /// Reference time of every date; the clock when null (tests pass one).
  final DateTime? now;

  @override
  State<CommunityManageScreen> createState() => _CommunityManageScreenState();
}

class _CommunityManageScreenState extends State<CommunityManageScreen> {
  late final CommunitiesRepository _communities = context
      .read<CommunitiesRepository>();
  late ManageTab _tab = widget.tab;

  /// The tabs shown so far: only those exist, and have asked for anything.
  final Set<ManageTab> _opened = {};
  pb.GetCommunityResponse? _answer;
  AppException? _error;
  CommunityRequestsCubit? _requests;
  CommunityPendingPostsCubit? _review;
  final _side = ShellSideColumnLease();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _side.dispose();
    unawaited(_requests?.close());
    unawaited(_review?.close());
    super.dispose();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final answer = await _communities.getCommunity(widget.communityId);
      if (!mounted) return;
      setState(() {
        _answer = answer;
        final community = answer.community;
        if (!community.role.canModerate) return;
        if (community.isPrivate) {
          _requests ??= CommunityRequestsCubit(
            communityId: widget.communityId,
            communities: _communities,
          )..load();
        }
        // Posts already waiting stay when the setting is turned off.
        if (community.postApprovalOn || widget.tab == ManageTab.review) {
          _review ??= CommunityPendingPostsCubit(
            communityId: widget.communityId,
            communities: _communities,
          )..load();
        }
      });
    } on AppException catch (error) {
      // A page that is already there stays.
      if (mounted && _answer == null) setState(() => _error = error);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communityPath(widget.communityId));
    }
  }

  List<ManageTab> get _tabs => [
    if (_requests != null) ManageTab.requests,
    if (_review != null) ManageTab.review,
    ManageTab.hidden,
    ManageTab.members,
    ManageTab.log,
  ];

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final moderates = answer?.community.role.canModerate ?? false;
    _side.set(
      context,
      active: answer != null,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (moderates && (_requests != null || _review != null)) _waiting(),
          CommunityStaffBox(
            owner: _ownerOf(answer!),
            moderators: answer.moderators,
          ),
          CommunityRulesBox(rules: answer.rules),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            children: [
              AppBackHeader(
                title: moderates ? 'Manage' : 'Members',
                subtitle: answer?.community.name ?? '',
                onBack: _back,
              ),
              Expanded(child: _body(context, moderates)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, bool moderates) {
    Widget centered(Widget child) =>
        Center(child: SingleChildScrollView(child: child));
    if (_error case final error?) {
      return centered(
        error is NotFoundException
            ? const CommunityUnavailableView()
            : AppErrorView(error: error, onRetry: _load),
      );
    }
    final answer = _answer;
    if (answer == null) {
      return const Align(
        alignment: Alignment.topCenter,
        child: UserListSkeleton(semanticsLabel: 'Loading community'),
      );
    }
    if (!moderates) {
      return widget.tab == ManageTab.members
          ? _members(context, answer)
          : centered(
              AppEmptyView(
                icon: Icons.lock_outline,
                title: communitiesErrorMessage(
                  CommunityForbiddenException(
                    CommunityForbiddenReason.notModerator,
                  ),
                ),
              ),
            );
    }
    final tabs = _tabs;
    final shown = tabs.contains(_tab) ? _tab : ManageTab.members;
    _opened.add(shown);
    return Column(
      children: [
        _bar(tabs, shown),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final tab in tabs)
                if (_opened.contains(tab))
                  Offstage(
                    key: ValueKey(tab),
                    offstage: tab != shown,
                    child: TickerMode(
                      enabled: tab == shown,
                      child: ExcludeFocus(
                        excluding: tab != shown,
                        child: _page(context, tab, answer),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _page(
    BuildContext context,
    ManageTab tab,
    pb.GetCommunityResponse answer,
  ) => switch (tab) {
    ManageTab.requests => RequestsTab(requests: _requests!, now: widget.now),
    ManageTab.review => ReviewTab(
      posts: _review!,
      everyone:
          answer.community.postApproval ==
          pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL,
      now: widget.now,
    ),
    ManageTab.hidden => HiddenTab(
      communityId: widget.communityId,
      viewerUserId: _viewerId(context),
      now: widget.now,
    ),
    ManageTab.members => _members(context, answer),
    ManageTab.log => LogTab(
      communityId: widget.communityId,
      viewerUserId: _viewerId(context),
      now: widget.now,
    ),
  };

  Widget _members(BuildContext context, pb.GetCommunityResponse answer) {
    final owner = _ownerOf(answer);
    return MembersTab(
      community: answer.community,
      staff: [
        if (owner != null) (owner, CommunityRole.owner),
        for (final person in answer.moderators)
          (person, CommunityRole.moderator),
      ],
      rules: [for (final rule in answer.rules) rule.title],
      viewerUserId: _viewerId(context),
      onChanged: () => unawaited(_load()),
      now: widget.now,
    );
  }

  static graph.UserListItem? _ownerOf(pb.GetCommunityResponse answer) =>
      answer.hasOwner() && answer.owner.user.userId.isNotEmpty
      ? answer.owner
      : null;

  String? _viewerId(BuildContext context) =>
      context.select((OnboardingBloc bloc) => bloc.state.myUserId);

  /// Rebuilds [build] when what waits changes: "2" and "20+", null for a list
  /// that is not there or not known.
  Widget _counted(Widget Function(String? requests, String? review) build) {
    String? requestsOf(CommunityRequestsState s) =>
        s.status == CommunityRequestsStatus.loading ||
            s.status == CommunityRequestsStatus.error
        ? null
        : waitingLabel(s.requests.length, more: s.hasMore);
    String? reviewOf(PendingPostsState s) =>
        s.status == PendingPostsStatus.loading ||
            s.status == PendingPostsStatus.error
        ? null
        : waitingLabel(s.posts.length, more: s.hasMore);
    return StreamBuilder(
      stream: _requests?.stream,
      builder: (_, _) => StreamBuilder(
        stream: _review?.stream,
        builder: (_, _) => build(
          _requests == null ? null : requestsOf(_requests!.state),
          _review == null ? null : reviewOf(_review!.state),
        ),
      ),
    );
  }

  Widget _bar(List<ManageTab> tabs, ManageTab shown) =>
      _counted((requests, review) {
        String counted(String label, String? count) =>
            count == null || count == '0' ? label : '$label, $count';
        return AppTabBar(
          autoWidth: true,
          style: AppTabBarStyle.zExplore,
          tabs: [
            for (final tab in tabs)
              AppTab(
                label: switch (tab) {
                  ManageTab.requests => counted('Requests', requests),
                  ManageTab.review => counted('To review', review),
                  ManageTab.hidden => 'Hidden',
                  ManageTab.members => 'Members',
                  ManageTab.log => 'Log',
                },
              ),
          ],
          selectedIndex: tabs.indexOf(shown),
          semanticLabel: 'Manage community',
          onChanged: (i) => setState(() => _tab = tabs[i]),
        );
      });

  Widget _waiting() => ContextPaneCard(
    title: 'Waiting for you',
    child: _counted((requests, review) {
      Widget row(ManageTab tab, IconData icon, String title, String? count) =>
          SettingsRow(
            icon: icon,
            title: title,
            trailing: Text(count ?? ''),
            onTap: () => setState(() => _tab = tab),
          );
      return Column(
        children: [
          if (_requests != null)
            row(
              ManageTab.requests,
              Icons.person_add_alt,
              'Join requests',
              requests,
            ),
          if (_review != null)
            row(
              ManageTab.review,
              Icons.fact_check_outlined,
              'Posts to review',
              review,
            ),
        ],
      );
    }),
  );
}
