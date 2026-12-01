part of 'profile_header.dart';

/// The phone Profile header (design screen 6, width < 600): a white band with
/// the wordmark and the round Share / Settings buttons, the avatar beside the
/// name (and the profile's status) and `@handle`, the bio, the "Joined" line,
/// the counts and the two action pills.
///
/// Same data, flags and actions as the navy hero ([_ProfileHero], which hands
/// its fields over): Edit profile and Share profile on the own profile;
/// Message and Follow on another's, with the overflow menu (Block / Mute /
/// Lists / Report) in the top row where Settings sits on the own profile.
class _ProfilePhoneHeader extends StatelessWidget {
  const _ProfilePhoneHeader({required this.hero});

  final _ProfileHero hero;

  @override
  Widget build(BuildContext context) {
    final profile = hero.profile;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canShare =
        hero.interactive && ShareLinksScope.maybeOf(context) != null;
    final look = _HeroButtonLook(
      AppProfilePhone.iconButton,
      lightInk: colors.onSurface,
    );

    final Widget? menu;
    if (hero.isOwnProfile || !hero.interactive) {
      menu = null;
    } else if (hero.showActions) {
      menu = _OverflowMenu(
        profile: profile,
        canReport: hero.canReport,
        listsEnabled: hero.listsEnabled,
        hero: look,
      );
    } else if (hero.canReport || hero.listsEnabled) {
      menu = _ReportOnlyMenu(
        profile: profile,
        canReport: hero.canReport,
        listsEnabled: hero.listsEnabled,
        hero: look,
      );
    } else {
      menu = null;
    }

    final Widget? primary;
    final Widget? secondary;
    if (!hero.interactive) {
      primary = null;
      secondary = null;
    } else if (hero.isOwnProfile) {
      primary = hero.onEditProfile == null
          ? null
          : _PhonePill(
              filled: true,
              onPressed: hero.onEditProfile,
              label: 'Edit profile',
            );
      secondary = canShare
          ? Builder(
              builder: (context) => _PhonePill(
                filled: false,
                onPressed: () => _shareProfile(context, profile.handle),
                label: 'Share profile',
              ),
            )
          : null;
    } else {
      primary = hero.showActions && !hero.isBlocking
          ? FollowButton(
              followedBy: hero.followedBy,
              source: FollowSource.profile,
              large: true,
            )
          : null;
      secondary = hero.onMessage != null && !hero.isBlocking
          ? _PhoneCircleButton(
              tooltip: 'Message @${profile.handle}',
              onPressed: hero.onMessage,
            )
          : null;
    }

    final links = <Uri, String?>{
      if (hero.interactive)
        for (final uri in postLinks(profile.bio)) uri: null,
      if (hero.website case final site?) site.uri: 'Website: ${site.host}',
    };
    final location = profile.location.trim();

    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        AppProfilePhone.padH,
        AppProfilePhone.padTop + hero.topInset,
        AppProfilePhone.padH,
        AppProfilePhone.padBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (hero.onBack case final back?) ...[
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: look.iconStyle,
                  icon: Icon(
                    Icons.arrow_back,
                    size: AppIconSize.md,
                    color: look.color,
                  ),
                  onPressed: back,
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    'DZEROTH',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.wordmark(theme).copyWith(
                      fontSize: AppProfilePhone.wordmarkSize,
                      fontWeight: FontWeight.w800,
                      letterSpacing: AppProfilePhone.wordmarkTracking,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
              if (canShare)
                Builder(
                  builder: (context) => IconButton(
                    tooltip: 'Share profile',
                    style: look.iconStyle,
                    icon: Icon(
                      Icons.ios_share,
                      size: AppIconSize.md,
                      color: look.color,
                    ),
                    onPressed: () => _shareProfile(context, profile.handle),
                  ),
                ),
              if (hero.isOwnProfile && hero.interactive) ...[
                const SizedBox(width: AppProfilePhone.iconGap),
                IconButton(
                  tooltip: 'Settings',
                  style: look.iconStyle,
                  icon: Icon(
                    Icons.settings_outlined,
                    size: AppIconSize.md,
                    color: look.color,
                  ),
                  onPressed: () => context.go(AppRouter.settingsPath),
                ),
              ],
              if (menu != null) ...[
                const SizedBox(width: AppProfilePhone.iconGap),
                menu,
              ],
            ],
          ),
          const SizedBox(height: AppProfilePhone.identityTop),
          Row(
            children: [
              AppAvatar(
                url: profile.avatarUrl,
                radius: AppProfilePhone.avatar / 2,
                bytes: hero.avatarBytes,
                name: profile.displayName,
              ),
              const SizedBox(width: AppProfilePhone.avatarGap),
              Expanded(child: _identity(context)),
            ],
          ),
          if (profile.bio.isNotEmpty) ...[
            const SizedBox(height: AppProfilePhone.bioTop),
            Text(
              profile.bio,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: AppProfilePhone.bioSize,
                height: AppProfilePhone.bioHeight,
                color: colors.onSurface,
              ),
            ),
          ],
          for (final link in links.entries)
            _PhoneLink(
              key: ValueKey(link.key),
              uri: link.key,
              label: link.value,
              onTap: hero.interactive
                  ? () => _openWebsite(context, link.key, hero.onOpenWebsite)
                  : null,
            ),
          if (location.isNotEmpty || hero.joined != null) ...[
            const SizedBox(height: AppProfilePhone.metaTop),
            Wrap(
              spacing: AppProfilePhone.metaGap,
              children: [
                if (location.isNotEmpty)
                  Semantics(
                    label: 'Location: $location',
                    excludeSemantics: true,
                    child: _meta(context, location),
                  ),
                if (hero.joined != null) _meta(context, hero.joined!),
              ],
            ),
          ],
          const SizedBox(height: AppProfilePhone.countsTop),
          if (hero.isBlocking)
            _BlockedBanner(handle: profile.handle)
          else
            _counts(context),
          if (primary != null || secondary != null) ...[
            const SizedBox(height: AppProfilePhone.actionsTop),
            Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                // Another profile: the Message circle, then the Follow pill,
                // right-aligned. Your own keeps two equal pills.
                mainAxisAlignment: hero.isOwnProfile
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.end,
                children: hero.isOwnProfile
                    ? [
                        if (primary != null) Expanded(child: primary),
                        if (primary != null && secondary != null)
                          const SizedBox(width: AppProfilePhone.buttonGap),
                        if (secondary != null) Expanded(child: secondary),
                      ]
                    : [
                        ?secondary,
                        if (primary != null && secondary != null)
                          const SizedBox(width: AppProfilePhone.buttonGap),
                        if (primary != null) Flexible(child: primary),
                      ],
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: const OrdinalSortKey(0),
      child: DecoratedBox(
        key: const ValueKey('profile-hero-background'),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        // Paints the counts' and links' ink over the band.
        child: Material(type: MaterialType.transparency, child: content),
      ),
    );
  }

  Widget _meta(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: AppProfilePhone.metaSize,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  /// Name (with the verified and protected marks) and the profile's status,
  /// over `@handle` (with "Follows you").
  Widget _identity(BuildContext context) {
    final profile = hero.profile;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppProfilePhone.nameGap,
          children: [
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: profile.displayName),
                    if (profile.subscriptionVerified) ...[
                      const TextSpan(text: '  '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Semantics(
                          label: 'Verified subscription account',
                          child: Icon(
                            Icons.verified,
                            size: AppIconSize.sm,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                    if (profile.isPrivate) ...[
                      const TextSpan(text: ' '),
                      const WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: ProtectedBadge(),
                      ),
                    ],
                  ],
                ),
                key: hero.nameKey,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: AppProfilePhone.nameSize,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
            ),
            if (profile.profileStatus.isNotEmpty)
              Text(
                profile.profileStatus,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: AppProfilePhone.statusSize,
                  fontWeight: FontWeight.w600,
                  color: AppProfilePhone.statusInk,
                ),
              ),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            Text(
              '@${profile.handle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: AppProfilePhone.handleSize,
                color: colors.onSurfaceVariant,
              ),
            ),
            if (hero.showFollowsYou) const _FollowsYouChip(),
          ],
        ),
      ],
    );
  }

  /// Posts (with `posts` on), Followers and Following, as "151 Posts"; the
  /// last two open their lists.
  Widget _counts(BuildContext context) {
    final profile = hero.profile;
    void open(String path) => context.push(
      path,
      extra: GraphListExtra(
        userId: profile.userId,
        displayName: profile.displayName,
      ),
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppProfilePhone.countsGap,
      children: [
        if (hero.showPostsCount)
          _PhoneStat(
            key: const ValueKey('profile-stat-posts'),
            count: profile.postsCount.toInt(),
            label: profile.postsCount == Int64.ONE ? 'Post' : 'Posts',
          ),
        _PhoneStat(
          key: const ValueKey('profile-stat-followers'),
          count: profile.followersCount.toInt(),
          label: 'Followers',
          onTap: hero.interactive
              ? () => open(AppRouter.followersPath(profile.handle))
              : null,
        ),
        _PhoneStat(
          key: const ValueKey('profile-stat-following'),
          count: profile.followingCount.toInt(),
          label: 'Following',
          onTap: hero.interactive
              ? () => open(AppRouter.followingPath(profile.handle))
              : null,
        ),
      ],
    );
  }
}

/// One count of the phone header: a bold number and its muted label on one
/// line. Read as "5 Followers"; a button when [onTap] is given.
class _PhoneStat extends StatelessWidget {
  const _PhoneStat({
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
    final base = theme.textTheme.bodyMedium?.copyWith(
      fontSize: AppProfilePhone.countsSize,
      color: colors.onSurfaceVariant,
    );
    return Semantics(
      button: onTap != null,
      label: '$count $label',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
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
                style: base,
                children: [
                  TextSpan(
                    // Compact numbers (1.2M); the spoken label has the whole.
                    text: NumberFormat.compact().format(count),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                  TextSpan(text: ' $label'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A link of the bio or the profile's website, in the accent text colour
/// (w600). Inert (read as text) while [onTap] is null (a preview).
class _PhoneLink extends StatelessWidget {
  const _PhoneLink({super.key, required this.uri, this.label, this.onTap});

  final Uri uri;

  /// The spoken label; null reads the host.
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Text(
      uri.host,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: AppProfilePhone.bioSize,
        fontWeight: FontWeight.w600,
        color: context.appColors.accentText,
      ),
    );
    final box = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        child: text,
      ),
    );
    final spoken = label ?? uri.host;
    if (onTap == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(label: spoken, excludeSemantics: true, child: box),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        link: true,
        label: spoken,
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: onTap,
          child: box,
        ),
      ),
    );
  }
}

/// A 36 dp action pill: navy ([filled]) or outlined. Real Filled / Outlined
/// buttons, so focus, ripple and semantics are the platform's.
class _PhonePill extends StatelessWidget {
  const _PhonePill({
    required this.filled,
    required this.onPressed,
    required this.label,
  });

  final bool filled;
  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const size = Size(0, AppProfilePhone.buttonHeight);
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: AppProfilePhone.buttonSize,
        fontWeight: FontWeight.w600,
      ),
    );
    if (filled) {
      return FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: size,
          backgroundColor: colors.onSurface,
          foregroundColor: colors.surface,
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: text,
      );
    }
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        foregroundColor: colors.onSurface,
        side: BorderSide(
          color: theme.brightness == Brightness.light
              ? AppProfilePhone.outlineLight
              : colors.outline,
        ),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      child: text,
    );
  }
}

/// The Message button on another profile: the envelope in a 36 dp outlined
/// circle inside a 48 dp hit target.
class _PhoneCircleButton extends StatelessWidget {
  const _PhoneCircleButton({required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: AppSpacing.minTapTarget,
        height: AppSpacing.minTapTarget,
      ),
      icon: Container(
        width: AppProfilePhone.buttonHeight,
        height: AppProfilePhone.buttonHeight,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.outline),
        ),
        child: Icon(
          Icons.mail_outline,
          size: AppFollowButton.circleIcon,
          color: colors.onSurface,
        ),
      ),
    );
  }
}
