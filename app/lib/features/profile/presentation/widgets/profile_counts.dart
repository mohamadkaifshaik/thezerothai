part of 'profile_header.dart';

/// Followers, following and, once there is one, the plans hosted. Each opens
/// its list.
class _ProfileCounts extends StatelessWidget {
  const _ProfileCounts({
    required this.profile,
    required this.plansHosted,
    required this.onPlansHosted,
    required this.interactive,
  });

  final identity.Profile profile;
  final int plansHosted;
  final VoidCallback? onPlansHosted;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    VoidCallback? open(String path) => interactive
        ? () => context.push(
            path,
            extra: GraphListExtra(
              userId: profile.userId,
              displayName: profile.displayName,
              verified: profile.verified,
              subscriptionVerified: profile.subscriptionVerified,
              followersCount: profile.followersCount.toInt(),
              followingCount: profile.followingCount.toInt(),
            ),
          )
        : null;
    final followers = profile.followersCount.toInt();
    return Wrap(
      spacing: AppProfileLayout.countsGap,
      children: [
        _Count(
          key: const ValueKey('profile-stat-followers'),
          count: followers,
          label: followers == 1 ? 'follower' : 'followers',
          onTap: open(AppRouter.followersPath(profile.handle)),
        ),
        _Count(
          key: const ValueKey('profile-stat-following'),
          count: profile.followingCount.toInt(),
          label: 'following',
          onTap: open(AppRouter.followingPath(profile.handle)),
        ),
        if (plansHosted > 0)
          _Count(
            key: const ValueKey('profile-stat-hosted'),
            count: plansHosted,
            label: plansHosted == 1 ? 'plan hosted' : 'plans hosted',
            onTap: interactive ? onPlansHosted : null,
          ),
      ],
    );
  }
}

/// The people the viewer follows who follow this person too, with their faces.
class _FollowedBy extends StatelessWidget {
  const _FollowedBy(this.ground);

  final graph.CommonGround ground;

  @override
  Widget build(BuildContext context) {
    final line = followedByLine(ground);
    if (line == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          AppFacepile(
            size: AppProfileLayout.followedByFace,
            items: [
              for (final user in ground.followedBy)
                AppFacepileItem(
                  url: user.avatarUrl,
                  name: user.displayName.isEmpty
                      ? user.handle
                      : user.displayName,
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              line,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A bold number and its muted label on one line, read once as "5 followers";
/// a button when [onTap] is given.
class _Count extends StatelessWidget {
  const _Count({
    super.key,
    required this.count,
    required this.label,
    this.onTap,
  });

  final int count;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: onTap != null,
      label: '$count $label',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.tag),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTapTarget,
            minWidth: AppSpacing.minTapTarget,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    // Short (1.2M); the spoken label has the whole number.
                    text: formatCompactCount(count),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                  ),
                  TextSpan(text: ' $label'),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: AppProfileLayout.countsSize,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
