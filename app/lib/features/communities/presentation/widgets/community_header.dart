import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_fab.dart';
import '../../../../shared/widgets/primitives/display/app_navy_hero.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/pin_to_home.dart';
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/user/follow_pill.dart';
import '../../../../shared/widgets/user/user_facepile.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pbenum.dart'
    show CommunityStatus;
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../domain/community_role.dart';
import '../bloc/community_detail_state.dart';
import 'community_avatar.dart';
import 'community_join_control.dart';
import 'community_about.dart' show communityModeratorsOf;
import 'community_row.dart';

/// A community's name as the page's navy hero draws it, without the hero's
/// colour: on a phone the hero title ([kNavyHeroTitleStyle]: 26 sp w800),
/// on tablet and desktop ([wide]) the 48 sp display title
/// ([NavyHeroDisplayTitle]). Shared by the Create preview so the preview
/// matches the page.
TextStyle? communityNameStyle(ThemeData theme, {bool wide = false}) {
  if (!wide) {
    return theme.textTheme.displaySmall?.merge(
      kNavyHeroTitleStyle.copyWith(color: theme.colorScheme.onSurface),
    );
  }
  return NavyHeroDisplayTitle.styleOf(theme)
      ?.copyWith(color: theme.colorScheme.onSurface);
}

/// The facepile's people: the most recently joined members once they are
/// known, else the owner and moderators `GetCommunity` returned.
List<graph.UserListItem> communityFacepileOf(CommunityDetailState state) =>
    state.recentMembers.isNotEmpty
    ? state.recentMembers
    : communityModeratorsOf(state);

/// The top of `/communities/:id`, drawn as the List page's navy hero (the
/// List detail design is the reference): on a phone ([AppNavyHero]) Back and
/// the options [menu] ride on it; on tablet and desktop ([wide]) it is the
/// navy card under the page's top bar ([AppNavyHeroCard]).
///
/// - Name and role badge, the description (2 lines; the About tab has it
///   whole), the facepile and "N members" (opens the members page).
/// - Buttons: Pin to Home, then Join / Joined for a member or visitor (a
///   Join in flight already reads "Joined", a Leave in flight "Join";
///   optimistic) or Edit community for the owner (who cannot leave). On tablet
///   and desktop "Post" and "Moderation log" join them; on a phone the
///   floating button posts and the log is in the options menu.
/// - A banned viewer sees the muted "You can't join this Community" and no
///   Pin.
/// - At [kMaxPinnedHomeTabs] pinned, Pin is disabled and a hint says why.
class CommunityHeader extends StatelessWidget {
  const CommunityHeader({
    super.key,
    required this.state,
    required this.onMembers,
    required this.onJoin,
    required this.onLeave,
    required this.onTogglePin,
    required this.onRetry,
    this.wide = false,
    this.onBack,
    this.menu,
    this.onCompose,
    this.onEdit,
    this.onModerationLog,
  });

  final CommunityDetailState state;
  final VoidCallback onMembers;
  final VoidCallback onJoin;
  final VoidCallback onLeave;
  final VoidCallback onTogglePin;
  final VoidCallback onRetry;

  /// The tablet and desktop look (the hero card).
  final bool wide;

  /// The phone's Back, on the hero.
  final VoidCallback? onBack;

  /// The phone's options menu, on the hero.
  final Widget? menu;

  /// Opens the composer on this community; null hides the "Post" button.
  final VoidCallback? onCompose;

  /// Opens the Edit community form; null hides the button. The screen passes
  /// it only for the owner of a community that is not archived.
  final VoidCallback? onEdit;

  /// Opens the moderation log from the tablet and desktop hero; null hides
  /// it (the phone has it in the options menu). The screen passes it only
  /// when the server's `viewer_role` is owner or moderator.
  final VoidCallback? onModerationLog;

  /// Whether the "Post" entry is offered for [state]: the caller is a
  /// member by the server's `viewer_role` (a banned or non-member viewer is
  /// not), the community is not archived (read-only), and no Join / Leave is
  /// in flight. The caller's own flags (`posts`, protected account) are the
  /// screen's to add.
  static bool communityComposeAllowed(CommunityDetailState state) {
    final community = state.community;
    if (community == null) return false;
    if (community.status == CommunityStatus.COMMUNITY_STATUS_ARCHIVED) {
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
    final Widget body;
    if (community == null) {
      body = state.status == CommunityDetailStatus.error
          ? Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppPillButton(
                label: "Couldn't load Community details. Retry",
                variant: AppButtonVariant.text,
                onDark: true,
                onPressed: onRetry,
              ),
            )
          : _HeaderPlaceholder(wide: wide);
    } else {
      body = wide ? _wideBody(context) : _phoneBody(context);
    }
    // Controls inside read the dark theme: the hero is navy in every theme.
    final themed = Theme(data: appDarkTheme, child: body);
    if (wide) {
      return AppNavyHeroCard(
        key: const ValueKey('community-hero'),
        child: themed,
      );
    }
    return AppNavyHero(
      key: const ValueKey('community-hero'),
      onBack: onBack,
      menu: menu,
      child: themed,
    );
  }

  bool get _banned => joinStateOf(state) == CommunityJoinState.banned;

  String? get _hint => _banned
      ? null
      : pinToHomeHint(
          pinned: state.pinned,
          full: state.pinFull,
          writeUnavailable: state.pinWriteUnavailable,
        );

  /// The hero's avatar sizes: phone, then tablet and desktop.
  static const double avatarSize = 48;
  static const double wideAvatarSize = 72;

  /// The name and, for the owner and moderators, the role badge; the
  /// community's avatar in front of them when it has one (no default tile
  /// here: the hero stays as designed for a community without a picture).
  Widget _nameRow(Widget name) {
    final community = state.community!;
    final badge = communityRoleBadge(community.role);
    final url = community.avatarUrl;
    return Row(
      children: [
        if (url.isNotEmpty) ...[
          CommunityAvatar(
            key: const ValueKey('community-hero-avatar'),
            url: url,
            size: wide ? wideAvatarSize : avatarSize,
          ),
          SizedBox(width: wide ? AppSpacing.md : AppSpacing.smd),
        ],
        Flexible(child: Semantics(header: true, child: name)),
        if (community.isPrivate) ...[
          const SizedBox(width: AppSpacing.sm),
          Semantics(
            label: 'Private community',
            child: const CommunityPrivateTag(color: AppPalette.pearl),
          ),
        ],
        if (badge != null) ...[
          const SizedBox(width: AppSpacing.sm),
          AppStatusPill(label: badge),
        ],
      ],
    );
  }

  /// The facepile and "N members", one button that opens the members page.
  Widget _members({
    required double faceSize,
    required Widget count,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final community = state.community!;
    final people = communityFacepileOf(state);
    return Semantics(
      button: true,
      label: '${communityMemberCountLabel(community)}, see members',
      excludeSemantics: true,
      onTap: onMembers,
      child: InkWell(
        onTap: onMembers,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (people.isNotEmpty) ...[
                  UserFacepile(
                    people: people,
                    size: faceSize,
                    ringColor: AppPalette.navy,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Flexible(child: count),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Join / Joined on navy, as the List's Follow / Following; on the phone
  /// ([equal]) one of the two equal 44 dp pills.
  Widget _joinButton({bool equal = false}) {
    final community = state.community!;
    final join = joinStateOf(state);
    final joined = join == CommunityJoinState.joined;
    final requested = join == CommunityJoinState.requested;
    final busy = state.joinBusy;
    final onTap = busy ? null : (joined || requested ? onLeave : onJoin);
    final (label, hover, spoken) = switch (join) {
      CommunityJoinState.joined => (
        'Joined',
        'Leave',
        'Joined ${community.name}, leave',
      ),
      CommunityJoinState.requested => (
        'Requested',
        'Withdraw',
        'Requested to join ${community.name}, withdraw',
      ),
      CommunityJoinState.request => (
        'Request to join',
        null,
        'Request to join ${community.name}',
      ),
      _ => ('Join', null, 'Join ${community.name}'),
    };
    return Semantics(
      container: true,
      button: true,
      enabled: !busy,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: FollowPill(
        label: label,
        hoverLabel: hover,
        style: joined || requested
            ? FollowPillStyle.outlined
            : FollowPillStyle.filled,
        onDark: true,
        height: equal ? AppSize.pillCompact : null,
        expanded: equal,
        busy: busy,
        onPressed: onTap,
      ),
    );
  }

  Widget _bannedText() => Semantics(
    label: kCommunityBannedText,
    excludeSemantics: true,
    child: const Text(kCommunityBannedText, style: kNavyHeroMetadataStyle),
  );

  Widget _phoneBody(BuildContext context) {
    final community = state.community!;
    final description = community.description.trim();
    final canPin =
        !state.pinBusy &&
        (state.pinned || (!state.pinFull && !state.pinWriteUnavailable));
    final hint = _hint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _nameRow(Text(community.name.trim(), style: kNavyHeroTitleStyle)),
        if (description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: kNavyHeroMetadataStyle,
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        _members(
          faceSize: 26,
          count: NavyHeroStat(
            count: community.memberCount.toInt(),
            noun: 'Member',
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (_banned)
          _bannedText()
        else
          Row(
            children: [
              Expanded(
                child: Semantics(
                  hint: state.pinned ? 'Unpin from Home' : null,
                  child: AppPillButton(
                    label: state.pinned ? 'Pinned to Home' : 'Pin to Home',
                    variant: state.pinned
                        ? AppButtonVariant.primary
                        : AppButtonVariant.outline,
                    compact: true,
                    onDark: true,
                    stretch: true,
                    onPressed: canPin ? onTogglePin : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: community.role.isOwner
                    ? AppPillButton(
                        label: 'Edit community',
                        variant: AppButtonVariant.outline,
                        compact: true,
                        onDark: true,
                        stretch: true,
                        onPressed: onEdit,
                      )
                    : _joinButton(equal: true),
              ),
            ],
          ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(hint, style: kNavyHeroMetadataStyle),
          ),
      ],
    );
  }

  Widget _wideBody(BuildContext context) {
    final theme = Theme.of(context);
    final community = state.community!;
    final description = community.description.trim();
    // On a phone outside the shell the floating button is not there.
    final compose = shellFabCovers(context) ? null : onCompose;
    final hint = _hint;
    const muted = AppPalette.mutedOnDark;
    final count = community.memberCount.toInt();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Community'.toUpperCase(),
          style: AppTextStyles.eyebrow(theme)
              .copyWith(color: AppPalette.tealElectric),
        ),
        const SizedBox(height: AppSpacing.sm),
        _nameRow(NavyHeroDisplayTitle(name: community.name)),
        if (description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontSize: AppListsLayout.heroWideBody,
              color: muted,
            ),
          ),
        ],
        _members(
          faceSize: 32,
          count: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$count',
                  style: const TextStyle(
                    fontSize: AppListsLayout.heroWideStat,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.pearl,
                  ),
                ),
                TextSpan(
                  text: count == 1 ? ' Member' : ' Members',
                  style: const TextStyle(
                    fontSize: AppListsLayout.heroWideBody,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_banned)
          _bannedText()
        else
          Wrap(
            spacing: AppListsLayout.heroButtonGap,
            runSpacing: AppListsLayout.heroButtonGap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (compose != null)
                AppPillButton(
                  label: 'Post',
                  icon: Icons.edit_outlined,
                  compact: true,
                  variant: AppButtonVariant.navy,
                  onPressed: compose,
                ),
              PinToHomeButton(
                onDark: true,
                pinned: state.pinned,
                full: state.pinFull,
                writeUnavailable: state.pinWriteUnavailable,
                busy: state.pinBusy,
                onToggle: onTogglePin,
              ),
              if (!community.role.isOwner) _joinButton(),
              if (onEdit != null)
                AppPillButton(
                  label: 'Edit community',
                  variant: AppButtonVariant.outline,
                  onDark: true,
                  onPressed: onEdit,
                ),
              if (onModerationLog != null)
                AppPillButton(
                  label: 'Moderation log',
                  variant: AppButtonVariant.outline,
                  onDark: true,
                  onPressed: onModerationLog,
                ),
            ],
          ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              hint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
      ],
    );
  }
}

/// The hero while `GetCommunity` is in flight: the loaded hero's shape,
/// block for block (name, one description line, the members row, the
/// buttons), so the tabs under it do not move much when it answers.
class _HeaderPlaceholder extends StatelessWidget {
  const _HeaderPlaceholder({required this.wide});

  final bool wide;

  /// A 48 dp slot holding a [height] pill, as the loaded buttons sit.
  static Widget _pills(double height, {required bool share}) {
    Widget pill(double width) =>
        AppSkeletonBlock(width: width, height: height, radius: AppRadius.pill);
    return SizedBox(
      height: AppSpacing.minTapTarget,
      child: Row(
        children: share
            ? [
                Expanded(child: pill(double.infinity)),
                const SizedBox(width: 10),
                Expanded(child: pill(double.infinity)),
              ]
            : [
                pill(120),
                const SizedBox(width: AppListsLayout.heroButtonGap),
                pill(96),
              ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    // The loaded lines' heights at the ambient text scale.
    final nameHeight = wide
        ? scaler.scale(AppListsLayout.heroWideTitle) *
              AppTypeTokens.displayLineHeight
        : scaler.scale(kNavyHeroTitleStyle.fontSize!) *
              kNavyHeroTitleStyle.height!;
    final lineHeight = wide
        ? scaler.scale(AppListsLayout.heroWideBody) *
              (theme.textTheme.bodyLarge?.height ?? 1.5)
        : scaler.scale(kNavyHeroMetadataStyle.fontSize!) *
              kNavyHeroMetadataStyle.height!;
    Widget line(double width) => SizedBox(
      height: lineHeight,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppSkeletonBlock(width: width, height: 12),
      ),
    );
    final members = SizedBox(
      height: AppSpacing.minTapTarget,
      child: Row(
        children: [
          AppSkeletonBlock(
            width: wide ? 32 : 26,
            height: wide ? 32 : 26,
            circle: true,
          ),
          const SizedBox(width: AppSpacing.sm),
          const AppSkeletonBlock(width: 96, height: 14),
        ],
      ),
    );
    return AppSkeletonScope(
      semanticsLabel: 'Loading Community',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: wide
            ? [
                AppSkeletonBlock(
                  width: 96,
                  height: scaler.scale(AppTypeTokens.eyebrowSize) * 1.33,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSkeletonBlock(width: 240, height: nameHeight),
                const SizedBox(height: AppSpacing.sm),
                line(260),
                members,
                _pills(36, share: false),
              ]
            : [
                AppSkeletonBlock(width: 200, height: nameHeight),
                const SizedBox(height: 4),
                line(220),
                const SizedBox(height: AppSpacing.xs),
                members,
                const SizedBox(height: AppSpacing.xs),
                _pills(44, share: true),
              ],
      ),
    );
  }
}
