import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/user/requests_entry_row.dart';
import 'community_join_control.dart';

/// The Posts tab of a private community for a viewer who is not a member:
/// the server never sends its posts, so the tab says why and offers the next
/// step. Drawn like [CommunityUnavailableView] (a muted icon, a 17 sp title,
/// a muted sentence, one pill), centred.
///
/// [join] is the header's join state: [CommunityJoinState.request] offers
/// "Request to join" ([onRequest]); [CommunityJoinState.requested] says the
/// request is waiting; a banned viewer gets no action.
class CommunityPrivateView extends StatelessWidget {
  const CommunityPrivateView({
    super.key,
    required this.join,
    this.onRequest,
    this.busy = false,
  });

  final CommunityJoinState join;
  final VoidCallback? onRequest;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final body = switch (join) {
      CommunityJoinState.requested =>
        "Your request to join is waiting for a moderator. You'll get a "
            "notification when it's approved.",
      CommunityJoinState.banned => "You can't join this community.",
      _ =>
        'Only members can see its posts and members. Ask to join and a '
            'moderator will review your request.',
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.lock_outline,
                size: AppIconSize.xl,
                color: muted,
              ),
            ),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(
                'This community is private',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: AppFontSize.title,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: muted,
                height: 1.45,
              ),
            ),
            if (join == CommunityJoinState.request && onRequest != null) ...[
              const SizedBox(height: AppSpacing.md),
              AppPillButton(
                key: const ValueKey('community-private-request'),
                label: 'Request to join',
                compact: true,
                onPressed: busy ? null : onRequest,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "N people asked to join · Review": the owner's and moderators' way in to
/// a private community's join requests, under the hero while any wait.
class CommunityRequestsBanner extends StatelessWidget {
  const CommunityRequestsBanner({
    super.key,
    required this.count,
    required this.onReview,
  });

  final int count;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final asked = count == 1
        ? '1 person asked to join'
        : '$count people asked to join';
    return RequestsEntryRow(
      key: const ValueKey('community-requests-banner'),
      icon: Icons.how_to_reg_outlined,
      title: 'Requests to join',
      count: '$count',
      semanticsLabel: '$asked, review requests',
      onTap: onReview,
    );
  }
}
