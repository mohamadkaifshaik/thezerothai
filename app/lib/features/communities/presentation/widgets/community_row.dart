import 'package:flutter/rendering.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../domain/community_look.dart';
import '../../domain/community_role.dart';
import 'community_avatar.dart';

/// The role badge text of [role] for the owner and moderators; null for a
/// plain member, a banned viewer or no role (the badge marks authority only).
String? communityRoleBadge(CommunityRole role) => switch (role) {
  CommunityRole.owner => 'Owner',
  CommunityRole.moderator => 'Moderator',
  _ => null,
};

/// One community as a row, the same on every page: its photo or drawing, its
/// whole name and one line of facts, with the viewer's badge when they run it.
/// The row is one button; [trailing] (Join) stands beside it, or under it once
/// large text leaves no room.
///
/// The composer's audience picker gives it a [role] and [selected] (one choice
/// of a group).
class CommunityRow extends StatelessWidget {
  const CommunityRow({
    super.key,
    required this.community,
    this.onTap,
    this.trailing,
    this.role,
    this.selected,
  });

  final pb.Community community;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// An ARIA role for the row on the web (null: a plain button).
  final SemanticsRole? role;

  /// Non-null makes the row one choice of a mutually exclusive group (spoken
  /// as selected or not).
  final bool? selected;

  /// The text size from which [trailing] moves under the text.
  static const double _stackFrom = 1.3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = communityFacts(community);
    final badge = communityRoleBadge(community.role);
    final row = Semantics(
      button: onTap != null,
      role: role,
      selected: selected,
      inMutuallyExclusiveGroup: selected == null ? null : true,
      label: [community.name, facts, ?badge].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppCommunitiesLayout.rowPaddingV,
          ),
          child: Row(
            children: [
              CommunityAvatar(
                url: community.avatarThumbUrl,
                scene: communityScene(community),
                size: AppCommunitiesLayout.rowTile,
                maxDecodePx: 96,
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      community.name,
                      style: AppTextStyles.dzRowTitle(theme),
                    ),
                    Text(
                      facts,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      AppStatusPill(label: badge),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final trailing = this.trailing;
    if (trailing == null) return row;
    if (MediaQuery.textScalerOf(context).scale(1) > _stackFrom) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row,
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start:
                  AppSpacing.md + AppCommunitiesLayout.rowTile + AppSpacing.smd,
              bottom: AppSpacing.sm,
            ),
            child: trailing,
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: row),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
          child: trailing,
        ),
      ],
    );
  }
}

/// The small lock and "Private" of a private community, beside its member
/// count (rows, cards, the hero). Decorative for screen readers: the row's
/// own label says "Private".
class CommunityPrivateTag extends StatelessWidget {
  const CommunityPrivateTag({super.key, this.color});

  /// Defaults to the muted text colour; the navy hero passes its own.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    return ExcludeSemantics(
      child: Row(
        key: const ValueKey('community-private-tag'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 14, color: tint),
          const SizedBox(width: 4),
          Text(
            'Private',
            style: theme.textTheme.bodySmall?.copyWith(
              color: tint,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
