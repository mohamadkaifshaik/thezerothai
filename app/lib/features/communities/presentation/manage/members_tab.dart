import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/post/menus/moderation_reason_dialog.dart';
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/user/person_row.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../graph/data/graph_repository.dart' show GraphPage;
import '../../../graph/presentation/bloc/user_list_cubit.dart';
import '../../../graph/presentation/bloc/user_list_state.dart';
import '../../../graph/presentation/widgets/user_list_row.dart';
import '../../data/communities_repository.dart';
import '../../domain/communities_feature_flag.dart';
import '../../domain/community_role.dart';
import '../../domain/community_search.dart';
import '../bloc/community_member_search_cubit.dart';
import '../bloc/community_moderation_cubit.dart';
import '../communities_error_messages.dart';
import '../widgets/community_member_actions.dart';
import '../widgets/community_row.dart' show communityRoleBadge;
import '../widgets/community_search_copy.dart';
import 'manage_list.dart';

/// Whom the list shows.
enum _Who {
  everyone('Everyone'),
  recent('New this week'),
  banned('Banned');

  const _Who(this.label);

  final String label;
}

/// The members of a community: who runs it first, then the others, the newest
/// first, with a search by handle over both.
///
/// Anyone who may read the list can follow people from it. A moderator gets a
/// menu on every row they may act on instead, and can narrow the list to who
/// is new this week and to who is banned. Ban and Remove ask why and take the
/// row out at once; it comes back if the call fails. A role comes from the
/// server's answer only.
class MembersTab extends StatefulWidget {
  const MembersTab({
    super.key,
    required this.community,
    required this.staff,
    required this.rules,
    required this.viewerUserId,
    required this.onChanged,
    this.now,
  });

  final pb.Community community;

  /// The owner and the moderators, as `GetCommunity` has them.
  final List<(graph.UserListItem, CommunityRole)> staff;

  /// The titles of the rules, to pick a reason from.
  final List<String> rules;
  final String? viewerUserId;

  /// Someone's role changed: the community has to be read again.
  final VoidCallback onChanged;
  final DateTime? now;

  @override
  State<MembersTab> createState() => _MembersTabState();
}

class _MembersTabState extends State<MembersTab> {
  late final CommunitiesRepository _communities = context
      .read<CommunitiesRepository>();
  late final UserListCubit _joined = _listOf(
    pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_JOINED,
  );
  UserListCubit? _bannedList;
  UserListCubit get _banned => _bannedList ??= _listOf(
    pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_BANNED,
  );
  late final CommunityModerationCubit _moderation = CommunityModerationCubit(
    communityId: widget.community.communityId,
    communities: _communities,
  );
  late final CommunityMemberSearchCubit _search = CommunityMemberSearchCubit(
    search: ({required prefix, required filter}) async {
      final found = await _communities.searchMembers(
        communityId: widget.community.communityId,
        prefix: prefix,
        filter: filter,
      );
      for (final member in found) {
        _roles[member.user.user.userId] = member.memberRole;
      }
      return found;
    },
  );
  final _searchText = TextEditingController();

  /// The role of everyone seen so far, by user id.
  final Map<String, CommunityRole> _roles = {};
  _Who _who = _Who.everyone;

  bool get _moderates => widget.community.role.canModerate;

  UserListCubit _listOf(pb.CommunityMemberFilter filter) => UserListCubit(
    fetchPage: ({required pageSize, required pageToken}) async {
      final page = await _communities.listMembers(
        communityId: widget.community.communityId,
        filter: filter,
        pageSize: pageSize,
        pageToken: pageToken,
      );
      for (final member in page.members) {
        _roles[member.user.user.userId] = member.memberRole;
      }
      return GraphPage(
        items: [for (final member in page.members) member.user],
        nextPageToken: page.nextPageToken,
      );
    },
  )..loadFirstPage();

  @override
  void dispose() {
    _searchText.dispose();
    unawaited(_search.close());
    unawaited(_joined.close());
    unawaited(_bannedList?.close());
    unawaited(_moderation.close());
    super.dispose();
  }

  void _show(_Who who) {
    setState(() => _who = who);
    _search.setScope(
      who == _Who.banned ? MemberSearchScope.banned : MemberSearchScope.members,
    );
  }

  Future<void> _act(
    CommunityMemberAction action,
    graph.UserListItem person,
  ) async {
    final handle = person.user.handle;
    final userId = person.user.userId;
    final (title, message, button, wire, done) = communityMemberActionCopy(
      action,
      handle,
    );
    final String? reason;
    if (action == CommunityMemberAction.ban ||
        action == CommunityMemberAction.remove) {
      reason = await askModerationReason(
        context,
        title: title,
        message: message,
        confirmLabel: button,
        rules: widget.rules,
      );
    } else {
      final confirmed = await showAppAlertConfirm(
        context,
        title: title,
        message: message,
        confirmLabel: button,
        // Only the new owner can undo a handover.
        destructive:
            action == CommunityMemberAction.removeModerator ||
            action == CommunityMemberAction.makeOwner,
      );
      reason = confirmed ? '' : null;
    }
    if (reason == null || !mounted || _moderation.state.isBusy(userId)) return;
    final leaves =
        action == CommunityMemberAction.ban ||
        action == CommunityMemberAction.unban ||
        action == CommunityMemberAction.remove;
    final list = _who == _Who.banned ? _banned : _joined;
    final row = leaves ? list.removeUser(userId) : null;
    final found = leaves ? _search.removeUser(userId) : null;
    final (:change, :error) = await _moderation.setRole(
      userId,
      wire,
      reason: reason,
    );
    if (error != null) {
      if (row != null) list.restoreItem(row.$1, row.$2);
      if (found != null) _search.restore(found.$1, found.$2);
      if (mounted) showAppSnack(context, communitiesErrorMessage(error));
      return;
    }
    if (!mounted) return;
    setState(() => _roles[userId] = change!.role);
    if (action == CommunityMemberAction.ban) {
      unawaited(_bannedList?.refresh());
    }
    widget.onChanged();
    showAppSnack(context, done);
  }

  @override
  Widget build(BuildContext context) {
    final searchOn =
        isFeatureEnabled(context, kFeatureCommunities) &&
        isFeatureEnabled(context, kFeatureCommunityMemberSearch);
    return BlocBuilder<CommunityMemberSearchCubit, MemberSearchState>(
      bloc: _search,
      builder: (context, search) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (searchOn && !search.unavailable)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.smd,
                AppSpacing.md,
                0,
              ),
              child: AppSearchBox(
                hint: kSearchMembersHint,
                label: kSearchMembersLabel,
                helperFor: (text) =>
                    memberSearchInputOf(text) == MemberSearchInput.tooShort
                    ? kMemberSearchTooShortHelper
                    : null,
                controller: _searchText,
                onChanged: _search.textChanged,
              ),
            ),
          if (_moderates)
            ManageChips(
              values: _Who.values,
              selected: _who,
              label: (who) => who.label,
              onSelected: _show,
            ),
          Expanded(
            child: searchOn && search.active
                ? _found(search)
                : BlocBuilder<UserListCubit, UserListState>(
                    // Each list keeps its own place.
                    key: ValueKey(_who),
                    bloc: _who == _Who.banned ? _banned : _joined,
                    builder: (context, state) => _list(state),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _found(MemberSearchState search) {
    final wrong = switch (search.status) {
      MemberSearchStatus.invalid => kMemberSearchInvalidHint,
      MemberSearchStatus.tooLong => kMemberSearchTooLongHint,
      _ => null,
    };
    final n = search.results.length;
    return ManageList(
      loading:
          search.status == MemberSearchStatus.loading && search.results.isEmpty,
      loadingLabel: 'Searching members',
      error: search.status == MemberSearchStatus.error ? search.error : null,
      empty: wrong != null
          ? AppEmptyView(icon: DzIcons.search, title: wrong)
          : AppEmptyView(
              icon: DzIcons.search,
              title: _who == _Who.banned
                  ? kNoBannedFoundTitle
                  : kNoMembersFoundTitle,
              subtitle: kNoMembersFoundHint,
            ),
      onLoad: () async => _search.retry(),
      onMore: () {},
      hasMore: false,
      loadingMore: false,
      moreFailed: false,
      lead: Semantics(
        liveRegion: true,
        child: ManageNote(
          n == 1
              ? '1 person matches @${search.resultsPrefix}'
              : '$n people match @${search.resultsPrefix}',
        ),
      ),
      rows: [for (final member in search.results) _row(member.user)],
    );
  }

  Widget _list(UserListState state) {
    final staff = {for (final (person, _) in widget.staff) person.user.userId};
    final weekAgo = (widget.now ?? DateTime.now()).subtract(
      const Duration(days: 7),
    );
    bool isNew(graph.UserListItem person) =>
        person.hasSince() && person.since.toDateTime().isAfter(weekAgo);
    final people = switch (_who) {
      _Who.everyone => [
        for (final person in state.items)
          if (!staff.contains(person.user.userId)) person,
      ],
      _Who.recent => [...state.items.where(isNew)],
      _Who.banned => state.items,
    };
    final others = widget.community.memberCount.toInt() - staff.length;
    return ManageList(
      loading: state.status == UserListStatus.loading,
      loadingLabel: 'Loading members',
      error: state.items.isEmpty ? state.error : null,
      empty: AppEmptyView(
        icon: DzIcons.people,
        title: switch (_who) {
          _Who.everyone => 'No members yet',
          _Who.recent => 'No one joined this week',
          _Who.banned => 'No one is banned',
        },
      ),
      onLoad: () => (_who == _Who.banned ? _banned : _joined).refresh(),
      onMore: () {
        final list = _who == _Who.banned ? _banned : _joined;
        unawaited(
          state.loadMoreError == null ? list.loadMore() : list.retryLoadMore(),
        );
      },
      // The newest come first: past the first who is not new there is no one
      // else of this week.
      hasMore:
          state.hasMore &&
          (_who != _Who.recent || people.length == state.items.length),
      loadingMore: state.status == UserListStatus.loadingMore,
      moreFailed: state.loadMoreError != null,
      rows: [
        if (_who == _Who.everyone && widget.staff.isNotEmpty) ...[
          const ManageHeading('Moderators'),
          for (final (person, role) in widget.staff) _row(person, role: role),
          if (people.isNotEmpty)
            ManageHeading('Members, ${formatCompactCount(others)}'),
        ],
        for (final person in people) _row(person),
      ],
    );
  }

  Widget _row(graph.UserListItem person, {CommunityRole? role}) {
    final user = person.user;
    final itsRole =
        role ??
        _roles[user.userId] ??
        (_who == _Who.banned ? CommunityRole.banned : CommunityRole.none);
    final self = user.userId == widget.viewerUserId;
    final badge = switch (communityRoleBadge(itsRole)) {
      final label? => AppStatusPill(
        label: label,
        tone: itsRole == CommunityRole.owner
            ? AppStatusTone.info
            : AppStatusTone.neutral,
      ),
      null => null,
    };
    if (!_moderates) {
      return UserListRow(
        key: ValueKey(user.userId),
        item: person,
        showDivider: false,
        onProfileTap: user.userId.isEmpty
            ? null
            : () => context.push(AppRouter.profileByIdPath(user.userId)),
        extraAction: badge,
      );
    }
    final actions = communityMemberActions(
      viewer: widget.community.role,
      target: itsRole,
      isSelf: self,
    );
    final name = user.displayName.isEmpty
        ? '@${user.handle}'
        : user.displayName;
    final verified = verifiedKindOf(
      brand: user.verified,
      subscriber: user.subscriptionVerified,
    );
    final since = person.hasSince() ? person.since.toDateTime() : null;
    final joined =
        since != null &&
            itsRole == CommunityRole.member &&
            (widget.now ?? DateTime.now()).difference(since).inDays < 7
        ? 'joined ${DateFormat.E().format(since.toLocal())}'
        : null;
    final detail = ['@${user.handle}', if (self) 'you', ?joined].join(', ');
    return PersonRow(
      key: ValueKey(user.userId),
      name: name,
      nameMaxLines: 2,
      avatarUrl: user.avatarUrl,
      detail: detail,
      verified: verified,
      isPrivate: user.isPrivate,
      onTap: user.userId.isEmpty
          ? null
          : () => context.push(AppRouter.profileByIdPath(user.userId)),
      semanticsLabel: [
        name,
        ?verified?.label,
        detail,
        ?communityRoleBadge(itsRole),
      ].join(', '),
      trailing: badge == null && actions.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge != null) ExcludeSemantics(child: badge),
                if (actions.isNotEmpty)
                  BlocSelector<
                    CommunityModerationCubit,
                    CommunityModerationState,
                    bool
                  >(
                    bloc: _moderation,
                    selector: (state) => state.isBusy(user.userId),
                    builder: (context, busy) => CommunityMemberActionsMenu(
                      handle: user.handle,
                      actions: actions,
                      busy: busy,
                      onSelected: (action) => _act(action, person),
                    ),
                  ),
              ],
            ),
    );
  }
}
