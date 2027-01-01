import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../icons/dz_icons.dart';
import '../../icons/dz_icon_data.dart';
import '../../icons/dz_icon.dart';
import '../../../features/engagement/domain/bookmarks_feature_flag.dart';
import '../../../features/engagement/presentation/saved_copy.dart';
import '../../../features/graph/data/graph_repository.dart';
import '../../../features/graph/domain/follow_requests_entry.dart';
import '../../../features/graph/domain/graph_list_extra.dart';
import '../../../features/communities/domain/communities_feature_flag.dart';
import '../../../features/lists/domain/lists_feature_flag.dart';
import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../features/posts/domain/posts_feature_flag.dart';
import '../../../features/rankings/domain/rankings_feature_flag.dart';
import '../../router/shell_entries.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../feature_flags/feature_flags.dart';
import '../../router/app_router.dart';
import '../../theme/app_theme.dart';

/// The account drawer of narrow layouts (phones, under 600dp; tablet and
/// desktop use the rail and the account chip menu, never this), opened by the
/// avatar button that starts every main page's top bar (`AppTopBar`). Top to
/// bottom: the account header (avatar, name and handle, which open the profile,
/// the Following / Followers counts, an aqua corner glow), up to four small
/// tinted tiles (Saved, Lists, Communities, Articles), then rows in groups:
/// Follow requests; Rankings, Full Story and Creator Studio; Subscriptions and Settings and
/// Privacy (Sign out lives in Settings, not here). Type is plain:
/// regular-weight row labels, medium tile labels, a semibold name. Every row
/// opens something, so none has an arrow. Plans is a primary destination (bar
/// and rail), so it has no row here (ADR-0034 3, D5).
///
/// It reads the profile the app already holds (`OnboardingBloc`): 0 RPCs. A
/// row closes the drawer, then navigates; the counts open the same lists as
/// the profile header. Each destination keeps its existing feature gate. The
/// whole drawer scrolls, so short screens and large text never overflow.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    final shellEntries = shellEntriesFor(context);
    final pendingRequests = context.select(
      (OnboardingBloc bloc) => bloc.state.pendingFollowRequestCount,
    );
    final showFollowRequests = followRequestsEntryVisible(context);
    final tiles = <_DrawerTile>[
      if (isFeatureEnabled(context, kFeatureBookmarks) &&
          isFeatureEnabled(context, kFeaturePosts))
        _DrawerTile(
          icon: DzIcons.save,
          label: kSavedTitle,
          onTap: () => _go(context, () => context.go(AppRouter.bookmarksPath)),
        ),
      // Needs `lists`.
      if (isFeatureEnabled(context, kFeatureLists))
        _DrawerTile(
          key: const ValueKey('drawer-lists'),
          icon: DzIcons.list,
          label: 'Lists',
          onTap: () => _go(context, () => context.go(AppRouter.listsPath)),
        ),
      // Needs `communities`.
      if (isFeatureEnabled(context, kFeatureCommunities))
        _DrawerTile(
          key: const ValueKey('drawer-communities'),
          icon: DzIcons.people,
          label: 'Communities',
          onTap: () =>
              _go(context, () => context.go(AppRouter.communitiesPath)),
        ),
      // Needs `posts` (the entry and route).
      if (isFeatureEnabled(context, kFeaturePosts))
        _DrawerTile(
          icon: DzIcons.document,
          label: 'Articles',
          onTap: () => _go(context, () => context.go(AppRouter.articlesPath)),
        ),
    ];
    Widget shellRow(ShellEntry entry) => _DrawerRow(
      key: ValueKey('shell-${entry.kind.name}'),
      icon: entry.icon,
      label: entry.label,
      onTap: () => _go(context, () => openShellEntry(context, entry)),
    );
    final groups = <List<Widget>>[
      [
        // A protected account's requests (or any pending count). Needs
        // `graph`; never `private_accounts` for a protected caller (undo rule).
        if (showFollowRequests)
          _DrawerRow(
            key: const ValueKey('drawer-follow-requests'),
            icon: DzIcons.personAdd,
            label: 'Follow requests',
            badge: pendingRequests > 0
                ? followRequestBadgeText(pendingRequests)
                : null,
            badgeSpoken: pendingRequests > 0
                ? followRequestBadgeSpoken(pendingRequests)
                : null,
            onTap: () =>
                _go(context, () => context.go(AppRouter.followRequestsPath)),
          ),
      ],
      [
        if (isFeatureEnabled(context, kFeatureRankings))
          _DrawerRow(
            key: const ValueKey('drawer-rankings'),
            icon: DzIcons.trophy,
            label: 'Rankings',
            onTap: () => _go(context, () => context.go(AppRouter.rankingsPath)),
          ),
        for (final entry in shellEntries)
          if (entry.kind != ShellKind.premium) shellRow(entry),
      ],
      [
        for (final entry in shellEntries)
          if (entry.kind == ShellKind.premium) shellRow(entry),
        _DrawerRow(
          icon: DzIcons.gear,
          label: 'Settings and Privacy',
          onTap: () => _go(context, () => context.go(AppRouter.settingsPath)),
        ),
      ],
    ].where((rows) => rows.isNotEmpty).toList();
    final dividerColor = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.drawerDividerDark
        : AppPalette.drawerDividerLight;
    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Divider(height: 1, thickness: 1, color: dividerColor),
    );
    return Drawer(
      // 320dp, never more than 85 % of the screen on a very narrow phone.
      width: math.min(
        AppSize.drawerWidth,
        MediaQuery.sizeOf(context).width * 0.85,
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          children: [
            if (profile != null) _AccountHeader(profile: profile),
            if (tiles.isNotEmpty) _TileGrid(tiles: tiles),
            for (final (i, rows) in groups.indexed) ...[
              if (i > 0 || profile != null || tiles.isNotEmpty) divider(),
              ...rows,
            ],
          ],
        ),
      ),
    );
  }

  /// Closes the drawer, then runs [action].
  static void _go(BuildContext context, VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.profile});

  final identity.Profile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final name = profile.displayName.isEmpty
        ? '@${profile.handle}'
        : profile.displayName;
    final tick = verifiedKindOf(
      brand: profile.verified,
      subscriber: profile.subscriptionVerified,
    );
    const glow = AppSize.drawerGlow;
    return Stack(
      children: [
        // The decorative corner glow: a big aqua disc cut by the drawer edge
        // and a mint one over it. Not part of the semantics.
        Positioned(
          top: 0,
          right: 0,
          width: glow,
          height: glow * 0.9,
          child: ExcludeSemantics(
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: -glow * 0.45,
                    right: -glow * 0.3,
                    width: glow,
                    height: glow,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: dark
                            ? AppDrawerGlow.aquaDark
                            : AppDrawerGlow.aquaLight,
                      ),
                    ),
                  ),
                  Positioned(
                    top: glow * 0.08,
                    right: -glow * 0.28,
                    width: glow * 0.6,
                    height: glow * 0.6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: dark
                            ? AppDrawerGlow.mintDark
                            : AppDrawerGlow.mintLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _person(context, name: name, tick: tick),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.lg,
                children: [
                  _CountLink(
                    count: profile.followingCount.toInt(),
                    label: 'Following',
                    onTap: () => _open(
                      context,
                      AppRouter.followingPath(profile.handle),
                      profile,
                    ),
                  ),
                  _CountLink(
                    count: profile.followersCount.toInt(),
                    label: 'Followers',
                    onTap: () => _open(
                      context,
                      AppRouter.followersPath(profile.handle),
                      profile,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The picture, name and handle: one button, which opens the profile.
  Widget _person(
    BuildContext context, {
    required String name,
    required VerifiedKind? tick,
  }) {
    final theme = Theme.of(context);
    final nameStyle = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: AppTypeTokens.weightLabel,
    );
    void open() => AppDrawer._go(
      context,
      () => context.go(AppRouter.profilePath(profile.handle)),
    );

    final row = Row(
      children: [
        AppAvatar(
          url: profile.avatarThumbUrl,
          radius: AppSize.drawerAvatar / 2,
          name: profile.displayName.isEmpty
              ? profile.handle
              : profile.displayName,
        ),
        const SizedBox(width: AppSpacing.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Your own tick after the name: the name ellipsizes, the tick
              // stays.
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: nameStyle,
                    ),
                  ),
                  if (tick != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    VerifiedBadge(kind: tick, nameStyle: nameStyle),
                  ],
                ],
              ),
              Text(
                '@${profile.handle}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (profile.handle.isNotEmpty)
          DzIcon(
            DzIcons.chevronRight,
            size: AppIconSize.lg,
            color: theme.colorScheme.onSurfaceVariant,
          ),
      ],
    );
    if (profile.handle.isEmpty) return row;
    return Semantics(
      button: true,
      label: [
        'View your profile',
        name,
        ?tick?.label,
        '@${profile.handle}',
      ].join(', '),
      excludeSemantics: true,
      onTap: open,
      child: AppInkWell(
        key: const ValueKey('drawer-profile'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: open,
        child: row,
      ),
    );
  }

  static void _open(BuildContext context, String path, identity.Profile who) {
    Navigator.of(context).pop();
    context.push(
      path,
      extra: GraphListExtra(
        userId: who.userId,
        displayName: who.displayName,
        verified: who.verified,
        subscriptionVerified: who.subscriptionVerified,
      ),
    );
  }
}

class _CountLink extends StatelessWidget {
  const _CountLink({
    required this.count,
    required this.label,
    required this.onTap,
  });

  final int count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: '$count $label',
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        focusOutset: AppFocusEdge.aroundText,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Center(
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$count',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: AppTypeTokens.weightUi,
                    ),
                  ),
                  TextSpan(
                    text: ' $label',
                    style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One quick tile of the grid: a tinted rounded card with an outline icon in
/// the primary colour and the label beside it.
class _DrawerTile {
  const _DrawerTile({
    this.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Key? key;
  final DzIconData icon;
  final String label;
  final VoidCallback onTap;
}

/// The tiles in two columns, tints in a checkerboard (blue, teal / teal,
/// blue) as in the design. With an odd count the last tile spans the full
/// width instead of leaving a hole: 1 tile is one wide card, 3 tiles are
/// 2 + 1. (A half-width tile with an empty cell beside it reads as a missing
/// item; a full-width card reads as intended.) With large text each has a row
/// of its own, or "Communities" would be drawn smaller than it was asked for.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<_DrawerTile> tiles;

  @override
  Widget build(BuildContext context) {
    final blue = context.appColors.infoTint;
    final teal = context.appColors.tealTint;
    final columns = MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 1 : 2;
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      final pair = tiles.skip(i).take(columns).toList();
      final row = i ~/ columns;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var c = 0; c < pair.length; c++) ...[
                if (c > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _TileCard(
                    tile: pair[c],
                    tint: (row + c).isEven ? blue : teal,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _TileCard extends StatelessWidget {
  const _TileCard({required this.tile, required this.tint});

  final _DrawerTile tile;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: tile.label,
      excludeSemantics: true,
      onTap: tile.onTap,
      child: Material(
        key: tile.key,
        color: tint,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: tile.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSize.drawerTile),
            child: Padding(
              // "Communities" fits at its full size in half a 360 dp phone's
              // drawer.
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  DzIcon(
                    tile.icon,
                    size: AppSize.drawerTileIcon,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        tile.label,
                        maxLines: 1,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: AppTypeTokens.weightMedium,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One 56dp destination row: a 24dp outline icon in the primary colour and a
/// regular-weight label.
class _DrawerRow extends StatelessWidget {
  const _DrawerRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.badgeSpoken,
  });

  final DzIconData icon;
  final String label;

  /// A count pill after the label (the follow-requests badge), and what a
  /// screen reader says for it.
  final String? badge;
  final String? badgeSpoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: badgeSpoken == null ? label : '$label, $badgeSpoken',
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.drawerRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              children: [
                DzIcon(
                  icon,
                  size: AppIconSize.lg,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: AppTypeTokens.weightBody,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  FollowRequestCountBadge(text: badge!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The follow requests count: "7", and "1000+" once the server's cap (1,000)
/// is reached (the count stops there, it may be higher).
String followRequestBadgeText(int count) =>
    count >= kPendingRequestsCap ? '$kPendingRequestsCap+' : '$count';

/// What a screen reader says for [followRequestBadgeText].
String followRequestBadgeSpoken(int count) => count >= kPendingRequestsCap
    ? '$kPendingRequestsCap or more waiting'
    : '$count waiting';

/// `GetMe.pending_follow_request_count` stops counting at this.
const kPendingRequestsCap = 1000;

/// A small strong pill (AA contrast, like the primary pill button) with a count; the number is also in the row's spoken
/// label, so this is excluded from semantics with the rest of the row.
class FollowRequestCountBadge extends StatelessWidget {
  const FollowRequestCountBadge({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: AppSpacing.lg),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: context.appColors.strongPillFill,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        maxLines: 1,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelMedium?.copyWith(
          color: context.appColors.strongPillLabel,
          fontWeight: AppTypeTokens.weightUi,
        ),
      ),
    );
  }
}

/// Whether the "Follow requests" entry is shown (drawer row, account menu of
/// wide layouts): [followRequestsAllowed] for the caller, and not while
/// `ListFollowRequests` is backed off for the session (`followRequestsUnavailable`).
/// Reads the caller from `OnboardingBloc` and the backoff from the
/// `GraphRepository` in the tree; 0 RPCs. Call it at build or open time.
bool followRequestsEntryVisible(BuildContext context) {
  final features = context.select(
    (OnboardingBloc bloc) => bloc.state.enabledFeatures,
  );
  final protected = context.select(
    (OnboardingBloc bloc) => bloc.state.profile?.isPrivate ?? false,
  );
  return followRequestsAllowed(
        enabledFeatures: features,
        isProtected: protected,
      ) &&
      !context.read<GraphRepository>().followRequestsUnavailable;
}
