import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/display/pin_to_home.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/layout/app_page_cover.dart';
import '../../../../shared/widgets/user/people_line.dart';
import '../../domain/community_look.dart';
import '../../domain/community_role.dart';
import '../bloc/community_detail_state.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import 'community_about.dart' show communityModeratorsOf;
import 'community_join_control.dart';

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
                builder: (context) => AppIconButton(
                  onCover: true,
                  icon: DzIcons.share,
                  tooltip: 'Share community',
                  onPressed: () => share(context),
                ),
              ),
            ?menu,
          ],
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                ? AppSpacing.md
                : AppProfileLayout.gutterWide,
            vertical: 14,
          ).copyWith(bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: community != null
                ? _text(context, community)
                : [
                    if (state.status == CommunityDetailStatus.error)
                      AppPillButton(
                        label: "Couldn't load community details. Retry",
                        variant: AppButtonVariant.text,
                        onPressed: onRetry,
                      )
                    else
                      const _Loading(),
                  ],
          ),
        ),
      ],
    );
  }

  List<Widget> _text(BuildContext context, pb.Community community) {
    final theme = Theme.of(context);
    final about = community.description.trim();
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final join = joinStateOf(state);
    final banned = join == CommunityJoinState.banned;
    final hint = banned
        ? null
        : pinToHomeHint(
            pinned: state.pinned,
            full: state.pinFull,
            writeUnavailable: state.pinWriteUnavailable,
          );
    return [
      Semantics(
        header: true,
        child: Text(
          community.name.trim(),
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: phone ? AppProfileLayout.namePhone : 28,
            height: phone ? 30 / 24 : 34 / 28,
            fontWeight: AppTypeTokens.weightDisplay,
          ),
        ),
      ),
      if (about.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          about,
          style: AppTextStyles.dzBody(theme)
              .copyWith(color: context.appColors.text2),
        ),
      ],
      const SizedBox(height: 2),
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
              icon: DzIcons.shield,
              variant: AppButtonVariant.navy,
              compact: true,
              onPressed: onManage,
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
              pinnedLabel: phone ? 'Pinned' : 'Pinned to Home',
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
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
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
          line(scaler.scale(phone ? 30 : 34), 180, 24),
          const SizedBox(height: 6),
          line(scaler.scale(22), 240, 14),
          const SizedBox(height: 2),
          line(
            AppSpacing.sm + math.max(kAppFacepileSize, scaler.scale(20)),
            140,
            16,
          ),
          line(AppSpacing.minTapTarget, 200, AppSize.pillCompact),
        ],
      ),
    );
  }
}
