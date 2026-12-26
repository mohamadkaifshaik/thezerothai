import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../features/auth/presentation/request_sign_out.dart';
import '../../../features/graph/data/graph_repository.dart';
import '../../../features/onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../router/app_router.dart';
import '../shell/app_drawer.dart'
    show
        FollowRequestCountBadge,
        followRequestBadgeSpoken,
        followRequestBadgeText,
        followRequestsEntryVisible;
import '../../theme/app_theme.dart';
import '../../icons/dz_icon.dart';
import '../../icons/dz_icons.dart';

enum _AccountAction { profile, followRequests, settings, signOut }

/// The account chip at the bottom of the navigation rail on wide layouts:
/// the 40dp avatar with, when [extended], the display name (and your own
/// verified tick after it), the handle and a "more" glyph, as wide as the
/// Post pill, with a pill-shaped highlight.
/// Tapping it opens a menu with Profile, Follow requests (a protected
/// account, with its pending count), Settings and Sign out (the destinations
/// that are not in the rail), like the drawer on phones.
///
/// It reads the profile the app already holds (`OnboardingBloc`): 0 RPCs.
/// Nothing is drawn until there is a profile.
class AppAccountChip extends StatelessWidget {
  const AppAccountChip({super.key, required this.extended});

  /// Show the name block next to the avatar (the labelled rail, >= 1200dp).
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    if (profile == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final name = profile.displayName.isEmpty
        ? '@${profile.handle}'
        : profile.displayName;
    final tick = verifiedKindOf(
      brand: profile.verified,
      subscriber: profile.subscriptionVerified,
    );
    final avatar = AppAvatar(
      url: profile.avatarThumbUrl,
      radius: AppSize.avatarMd / 2,
      name: profile.displayName.isEmpty ? profile.handle : profile.displayName,
    );
    // Rule at build time; the backoff is read again when the menu opens.
    final entryAllowed = followRequestsEntryVisible(context);
    final pending = context.select(
      (OnboardingBloc bloc) => bloc.state.pendingFollowRequestCount,
    );
    return PopupMenuButton<_AccountAction>(
      tooltip: 'Account menu',
      position: PopupMenuPosition.over,
      // dz.css `.rail .acct`: the hover, press and focus highlight is a pill
      // (a circle around the avatar alone).
      borderRadius: BorderRadius.circular(AppRadius.pill),
      onSelected: (action) => _onSelected(context, action, profile.handle),
      itemBuilder: (menuContext) => [
        if (profile.handle.isNotEmpty)
          PopupMenuItem(
            value: _AccountAction.profile,
            child: AppMenuItemRow(icon: DzIcons.person, label: 'Profile'),
          ),
        if (entryAllowed &&
            !context.read<GraphRepository>().followRequestsUnavailable)
          PopupMenuItem(
            value: _AccountAction.followRequests,
            child: _FollowRequestsItem(count: pending),
          ),
        PopupMenuItem(
          value: _AccountAction.settings,
          child: AppMenuItemRow(icon: DzIcons.gear, label: 'Settings'),
        ),
        PopupMenuItem(
          value: _AccountAction.signOut,
          child: AppMenuItemRow(icon: DzIcons.out, label: 'Sign out'),
        ),
      ],
      child: AppFocusEdge(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: extended
                ? const EdgeInsets.symmetric(
                    horizontal: AppSpacing.smd,
                    vertical: AppSpacing.sm,
                  )
                : const EdgeInsets.all(AppSpacing.xs),
            child: extended
                ? Row(
                    children: [
                      avatar,
                      const SizedBox(width: AppSpacing.smd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Your own tick after the name. A tap on it opens
                            // its sheet, not the menu.
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.dzRowTitleS(theme),
                                  ),
                                ),
                                if (tick != null) ...[
                                  const SizedBox(width: AppSpacing.xs),
                                  VerifiedBadge(
                                    kind: tick,
                                    nameStyle: AppTextStyles.dzRowTitleS(theme),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '@${profile.handle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      DzIcon(
                        DzIcons.more,
                        size: AppIconSize.md,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  )
                : avatar,
          ),
        ),
      ),
    );
  }

  static void _onSelected(
    BuildContext context,
    _AccountAction action,
    String handle,
  ) {
    switch (action) {
      case _AccountAction.profile:
        context.go(AppRouter.profilePath(handle));
      case _AccountAction.followRequests:
        context.go(AppRouter.followRequestsPath);
      case _AccountAction.settings:
        context.go(AppRouter.settingsPath);
      case _AccountAction.signOut:
        unawaited(requestSignOut(context));
    }
  }
}

/// The "Follow requests" menu item: the label and, with requests pending, the
/// same count pill as the drawer row, spoken as one label.
class _FollowRequestsItem extends StatelessWidget {
  const _FollowRequestsItem({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: count > 0
          ? 'Follow requests, ${followRequestBadgeSpoken(count)}'
          : 'Follow requests',
      excludeSemantics: true,
      child: AppFocusEdge(
        outset: AppFocusEdge.aroundText,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Flexible(
              child: Text(
                'Follow requests',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: AppSpacing.sm),
              FollowRequestCountBadge(text: followRequestBadgeText(count)),
            ],
          ],
        ),
      ),
    );
  }
}
