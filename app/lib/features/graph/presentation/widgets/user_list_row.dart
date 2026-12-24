import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/session/user_ids.dart';
import '../../../../core/telemetry/analytics_event.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/user/follow_button.dart';
import '../../../../shared/widgets/user/person_row.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../data/graph_repository.dart';
import '../bloc/relationship_cubit.dart';
import '../bloc/relationship_state.dart';

/// One row in any graph user list (followers, following, blocked, muted) and
/// in the "Who to follow" card.
///
/// The [FollowButton] (when [trailing] is not supplied) is seeded directly
/// from `item.relationship` — the server fills it from the caller's own
/// graph at 0 extra reads — so a page of rows never triggers a
/// `GetRelationships` call.
class UserListRow extends StatelessWidget {
  const UserListRow({
    super.key,
    required this.item,
    this.trailing,
    this.onProfileTap,
    this.onFollowed,
    this.onGone,
    this.onDismiss,
    this.showDivider = true,
    this.extraAction,
    this.followSource = FollowSource.list,
    this.followsViewer = false,
    this.subtitle,
    this.handleNote,
    this.line,
    this.homeSuggestion = false,
    this.exploreSuggestion = false,
  });

  /// A short line under the @handle (why the person is shown: the message
  /// picker's suggestions); null or empty draws nothing.
  final String? subtitle;

  /// Said after the @handle, on its line ("blocked Dec 12"); alone for a row
  /// that has no handle to show.
  final String? handleNote;

  /// What the viewer shares with them, in place of the bio.
  final String? line;

  /// The compact suggestion shown at the top of the phone's Home feed.
  final bool homeSuggestion;

  /// The compact For you suggestion in phone Explore.
  final bool exploreSuggestion;

  /// The person follows the viewer, so the not-following button reads
  /// "Follow back" (the viewer's own Followers list). Ignored with a
  /// [trailing].
  final bool followsViewer;

  /// Where the row is shown, for the `follow` usage event.
  final FollowSource followSource;

  /// A second control after the follow button (or the trailing one), measured
  /// with it (the List members page: Remove for the owner).
  final Widget? extraAction;

  final graph.UserListItem item;

  /// Opts a browsing surface into profile navigation. Selection surfaces
  /// (such as the message recipient picker) keep their existing row action.
  final VoidCallback? onProfileTap;

  /// Overrides the default [FollowButton] trailing widget (e.g. an
  /// Unblock/Unmute action button in Settings' managed-accounts screens).
  final Widget? trailing;

  /// Called once the server confirmed a follow made from the default
  /// [FollowButton] (the state is FOLLOWING or REQUESTED, not updating, no
  /// error). Not called for the optimistic step, so a rejected follow rolls
  /// back and shows its message in the row; a caller that removes the row on
  /// this call never loses the rollback. Ignored with a [trailing].
  final VoidCallback? onFollowed;

  /// Called, once and with no message, when the follow is refused with
  /// NOT_FOUND: the account is blocked, suspended or deleted (the server
  /// answers the same for all three, L-1). A caller that offers
  /// accounts, like the "Who to follow" card, removes the row on this call.
  /// Ignored with a [trailing].
  final VoidCallback? onGone;

  /// Shows a 48dp "x" after the control and calls this when it is tapped
  /// (the "Who to follow" card's local dismiss).
  final VoidCallback? onDismiss;

  /// The hairline under the row; a card turns it off for its last row.
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final user = applyUserSummaryOverlay(
      item.user,
      watchUserSummary(context, item.user.userId),
    );
    final theme = Theme.of(context);
    final onFollowed = this.onFollowed;
    final onGone = this.onGone;
    final onDismiss = this.onDismiss;
    // An account that is gone (the tombstone id): not openable and nothing to
    // do to it, so no follow, no managing action and no profile tap.
    final gone = isUnavailableUserId(user.userId);
    // A row the server may name but not show (it blocked the viewer): no
    // profile, no handle, but the managing action ([trailing]) stays so the
    // viewer can still unblock or unmute it.
    final hidden = item.unavailable && !gone;
    final onProfileTap = gone || hidden ? null : this.onProfileTap;
    final name = hidden
        ? kHiddenAccountName
        : user.displayName.isNotEmpty
        ? user.displayName
        : (user.handle.isNotEmpty
              ? '@${user.handle}'
              : (gone ? kUnavailableAccountName : '@'));
    final verified = verifiedKindOf(
      brand: user.verified,
      subscriber: user.subscriptionVerified,
    );
    final bio = line ?? item.bio.trim();
    final handle = '@${user.handle}';
    final handleLine = handleNote != null
        ? '$handle, $handleNote'
        : exploreSuggestion && bio.isNotEmpty
        ? '$handle · $bio'
        : handle;
    final Widget? control = gone
        ? null
        : hidden
        ? trailing
        : trailing ??
              BlocProvider(
                create: (context) => RelationshipCubit(
                  graphRepository: context.read<GraphRepository>(),
                  userId: user.userId,
                  initial: graph.Relationship(
                    userId: user.userId,
                    followState: item.relationship.followState,
                    blocking: item.relationship.blocking,
                    muting: item.relationship.muting,
                  ),
                ),
                child: onFollowed == null
                    ? FollowButton(
                        onGone: onGone,
                        source: followSource,
                        followedBy: followsViewer,
                        homeSuggestion: homeSuggestion,
                        exploreSuggestion: exploreSuggestion,
                      )
                    : BlocListener<RelationshipCubit, RelationshipState>(
                        listenWhen: (before, after) =>
                            after.isConfirmedFollow &&
                            !before.isConfirmedFollow,
                        listener: (context, state) => onFollowed(),
                        child: FollowButton(
                          onGone: onGone,
                          source: followSource,
                          followedBy: followsViewer,
                          homeSuggestion: homeSuggestion,
                          exploreSuggestion: exploreSuggestion,
                        ),
                      ),
              );
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final reason = subtitle?.trim() ?? '';
    final row = PersonRow(
      name: name,
      nameMaxLines: 2,
      avatarUrl: user.avatarUrl,
      // No name to take initials from: the person glyph.
      avatarName: hidden || gone ? '' : null,
      detail: hidden || (gone && user.handle.isEmpty)
          ? handleNote?.replaceRange(0, 1, handleNote![0].toUpperCase())
          : handleLine,
      verified: verified,
      isPrivate: user.isPrivate,
      divider: showDivider,
      padding: onDismiss == null
          ? PersonRow.defaultPadding
          : const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
      onTap: onProfileTap,
      below: [
        if (reason.isNotEmpty)
          Text(
            reason,
            key: const ValueKey('user-row-subtitle'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        // What they share with the viewer, else the profile bio (the
        // server's UserListItem.bio): one or two lines, hidden when empty.
        if (!homeSuggestion && !exploreSuggestion && bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs / 2),
            child: Text(
              bio,
              key: const ValueKey('user-row-bio'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
      trailing: control == null && onDismiss == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (control != null)
                  if (extraAction == null)
                    control
                  else
                    Flexible(
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [control, extraAction!],
                      ),
                    ),
                if (onDismiss != null)
                  AppIconButton(
                    icon: Icons.close,
                    tooltip: 'Dismiss @${user.handle}',
                    onPressed: onDismiss,
                  ),
              ],
            ),
    );
    return onProfileTap == null ? row : Semantics(link: true, child: row);
  }
}
