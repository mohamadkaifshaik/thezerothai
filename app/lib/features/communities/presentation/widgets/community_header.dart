import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_fab.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../shared/widgets/primitives/display/pin_to_home.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/layout/app_page_cover.dart';
import '../../../../shared/widgets/user/people_line.dart';
import '../../domain/community_look.dart';
import '../../domain/community_role.dart';
import '../bloc/community_detail_state.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import 'community_about.dart' show communityModeratorsOf;
import 'community_avatar.dart';
import 'community_join_control.dart';
import 'community_row.dart' show communityRoleBadge;

/// The facepile's people: the most recently joined members once they are
/// known, else the owner and moderators `GetCommunity` returned.
List<graph.UserListItem> communityFacepileOf(CommunityDetailState state) =>
    state.recentMembers.isNotEmpty
    ? state.recentMembers
    : communityModeratorsOf(state);

/// The top of a community's page, the same as a List's: the drawing of its
/// category with Back, Share and the menu on it, then its name, what it is
/// about, who is in it and what to do with it.
///
/// Join and Leave are optimistic: a Join in flight already reads "Joined". The
/// owner, who cannot leave, has Edit in their place. A banned viewer reads
/// that they can't join, and has no Pin. At [kMaxPinnedHomeTabs] pinned, Pin
/// is off and a hint says why.
class CommunityHeader extends StatelessWidget {
  const CommunityHeader({
    super.key,
    required this.communityId,
    required this.state,
    required this.onBack,
    required this.onMembers,
    required this.onJoin,
    required this.onLeave,
    required this.onTogglePin,
    required this.onRetry,
    this.menu,
    this.onShare,
    this.onCompose,
    this.onEdit,
    this.onManage,
    this.waiting = '0',
  });

  final String communityId;
  final CommunityDetailState state;
  final VoidCallback onBack;
  final VoidCallback onMembers;
  final VoidCallback onJoin;
  final VoidCallback onLeave;
  final VoidCallback onTogglePin;
  final VoidCallback onRetry;
  final Widget? menu;

  /// Called with the button's own context (the menu opens from it); null
  /// hides Share.
  final ValueChanged<BuildContext>? onShare;

  /// Opens the composer on this community; null hides "Post". A phone has the
  /// floating button for it.
  final VoidCallback? onCompose;

  /// Opens the Edit form; null hides the button. The screen passes it only
  /// for the owner of a community that is not archived.
  final VoidCallback? onEdit;

  /// Opens Manage; null hides the button (only the owner and moderators have
  /// it).
  final VoidCallback? onManage;

  /// How much waits there: "5", "20+", "0" for nothing.
  final String waiting;

  /// The drawing on the cover.
  static AppSceneKind sceneFor(String id, CommunityDetailState state) =>
      switch (state.community) {
        final community? => communityScene(community),
        null => sceneOf(id),
      };

  /// Whether the "Post" entry is offered for [state]: the caller is a
  /// member by the server's `viewer_role` (a banned or non-member viewer is
  /// not), the community is not archived (read-only), and no Join / Leave is
  /// in flight. The caller's own flags (`posts`, protected account) are the
  /// screen's to add.
  static bool communityComposeAllowed(CommunityDetailState state) {
    final community = state.community;
    if (community == null) return false;
    if (community.status == pb.CommunityStatus.COMMUNITY_STATUS_ARCHIVED) {
      return false;
    }
    return joinStateOf(state) == CommunityJoinState.joined && !state.joinBusy;
  }

  /// What the control shows for [state].
  static CommunityJoinState joinStateOf(CommunityDetailState state) {
    final role = state.community?.role ?? CommunityRole.none;
    if (role == CommunityRole.banned || state.bannedByRefusal) {
      return CommunityJoinState.banned;
    }
    final private = state.community?.isPrivate ?? false;
    if (state.joinedOptimistically) {
      return private ? CommunityJoinState.requested : CommunityJoinState.joined;
    }
    if (state.leftOptimistically) {
      return private ? CommunityJoinState.request : CommunityJoinState.join;
    }
    if (role.isMember) return CommunityJoinState.joined;
    if (role == CommunityRole.requested) return CommunityJoinState.requested;
    return private ? CommunityJoinState.request : CommunityJoinState.join;
  }

  @override
  Widget build(BuildContext context) {
    final community = state.community;
    final share = onShare;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPageCover(
          scene: sceneFor(communityId, state),
          onBack: onBack,
          actions: [
            if (share != null)
              Builder(
                builder: (context) => AppIconButton.dz(
                  onCover: true,
                  icon: DzIcons.share,
                  tooltip: 'Share Community',
                  onPressed: () => share(context),
                ),
              ),
            ?menu,
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) => Padding(
            padding: EdgeInsets.symmetric(
              horizontal: constraints.maxWidth < AppBreakpoints.mobile
                  ? AppSpacing.md
                  : AppProfileLayout.gutterWide,
              vertical: AppSpacing.smd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: community != null
                  ? _text(context, community)
                  : [
                      if (state.status == CommunityDetailStatus.error)
                        AppPillButton(
                          label: "Couldn't load Community details. Retry",
                          variant: AppButtonVariant.text,
                          onPressed: onRetry,
                        )
                      else
                        const _Loading(),
                    ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _text(BuildContext context, pb.Community community) {
    final theme = Theme.of(context);
    final about = community.description.trim();
    final badge = communityRoleBadge(community.role);
    final join = joinStateOf(state);
    final banned = join == CommunityJoinState.banned;
    // On a phone in the shell the floating button posts.
    final compose = shellFabCovers(context) ? null : onCompose;
    final hint = banned
        ? null
        : pinToHomeHint(
            pinned: state.pinned,
            full: state.pinFull,
            writeUnavailable: state.pinWriteUnavailable,
          );
    return [
      Row(
        spacing: AppSpacing.smd,
        children: [
          // A community without a photo has its drawing above.
          if (community.avatarUrl.isNotEmpty)
            CommunityAvatar(
              key: const ValueKey('community-header-photo'),
              url: community.avatarUrl,
              size: AppCommunitiesLayout.rowTile,
            ),
          Expanded(
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    community.name.trim(),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: AppProfileLayout.namePhone,
                      height: AppTypeTokens.displayLineHeight,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (badge != null) AppStatusPill(label: badge),
              ],
            ),
          ),
        ],
      ),
      if (about.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xs),
        Text(about, style: theme.textTheme.bodyLarge),
      ],
      PeopleLine(
        faces: communityFacepileOf(state),
        counts: [(community.memberCount.toInt(), 'member', 'members')],
        audience: community.isPrivate ? 'private' : 'public',
        hint: 'Shows the members',
        onTap: onMembers,
      ),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (onManage != null)
            AppPillButton(
              label: waiting == '0' ? 'Manage' : 'Manage, $waiting',
              semanticsLabel: waiting == '0'
                  ? 'Manage community'
                  : 'Manage community, $waiting waiting',
              icon: Icons.shield_outlined,
              variant: AppButtonVariant.navy,
              compact: true,
              onPressed: onManage,
            ),
          if (compose != null)
            AppPillButton(
              label: 'Post',
              semanticsLabel: 'Post in ${community.name}',
              variant: onManage == null
                  ? AppButtonVariant.navy
                  : AppButtonVariant.outline,
              compact: true,
              onPressed: compose,
            ),
          if (community.role.isOwner)
            AppPillButton(
              label: 'Edit community',
              variant: AppButtonVariant.outline,
              compact: true,
              onPressed: onEdit,
            )
          else
            CommunityJoinControl(
              state: join,
              name: community.name,
              busy: state.joinBusy,
              onJoin: onJoin,
              onLeave: onLeave,
            ),
          if (!banned)
            PinToHomeButton(
              pinned: state.pinned,
              full: state.pinFull,
              writeUnavailable: state.pinWriteUnavailable,
              busy: state.pinBusy,
              onToggle: onTogglePin,
            ),
        ],
      ),
      if (hint != null) Text(hint, style: theme.textTheme.bodySmall),
    ];
  }
}

/// The name, a line about it, the people and the buttons on their way: as tall
/// as they will be, so that the tabs do not move.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final about = Theme.of(context).textTheme.bodyLarge!;
    Widget line(double height, double width, double bar) => SizedBox(
      height: height,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppSkeletonBlock(width: width, height: bar),
      ),
    );
    return AppSkeletonScope(
      semanticsLabel: 'Loading community',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            scaler.scale(AppProfileLayout.namePhone) *
                AppTypeTokens.displayLineHeight,
            180,
            24,
          ),
          const SizedBox(height: AppSpacing.xs),
          line(scaler.scale(about.fontSize!) * about.height!, 240, 14),
          line(AppSpacing.minTapTarget, 140, 16),
          line(AppSpacing.minTapTarget, 200, AppSize.pillCompact),
        ],
      ),
    );
  }
}
