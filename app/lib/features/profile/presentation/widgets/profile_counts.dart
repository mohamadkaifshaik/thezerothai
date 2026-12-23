part of 'profile_header.dart';

class _CountsRow extends StatelessWidget {
  const _CountsRow({
    required this.profile,
    required this.showPostsCount,
    this.interactive = true,
  });

  final identity.Profile profile;
  final bool showPostsCount;

  /// False: the counts read the same but open nothing (a preview).
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.lg,
      children: [
        if (showPostsCount) _PostsCount(count: profile.postsCount),
        _CountLink(
          count: profile.followingCount.toInt(),
          label: 'Following',
          onTap: interactive
              ? () => context.push(
                  AppRouter.followingPath(profile.handle),
                  extra: GraphListExtra(
                    userId: profile.userId,
                    displayName: profile.displayName,
                    verified: profile.verified,
                    subscriptionVerified: profile.subscriptionVerified,
                  ),
                )
              : null,
        ),
        _CountLink(
          count: profile.followersCount.toInt(),
          label: 'Followers',
          onTap: interactive
              ? () => context.push(
                  AppRouter.followersPath(profile.handle),
                  extra: GraphListExtra(
                    userId: profile.userId,
                    displayName: profile.displayName,
                    verified: profile.verified,
                    subscriptionVerified: profile.subscriptionVerified,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

/// "12 Posts" (display only: the Posts tab below is the way in).
class _PostsCount extends StatelessWidget {
  const _PostsCount({required this.count});

  final Int64 count;

  @override
  Widget build(BuildContext context) {
    final label = count == Int64.ONE ? 'Post' : 'Posts';
    return Semantics(
      label: '$count $label',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$count ',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: label, style: _mutedLabel(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Count labels ("Posts", "Followers") read secondary to the bold number.
TextStyle? _mutedLabel(BuildContext context) =>
    Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

class _CountLink extends StatelessWidget {
  const _CountLink({
    required this.count,
    required this.label,
    required this.onTap,
  });

  final int count;
  final String label;

  /// Null: the same look, but not a button (a preview).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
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
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$count ',
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: label, style: _mutedLabel(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
