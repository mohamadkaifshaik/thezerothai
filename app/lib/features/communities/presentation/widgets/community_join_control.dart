import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';

/// What [CommunityJoinControl] shows. The caller maps the server's
/// `viewer_role` (plus its own in-flight and refused-join state) to one of
/// these; the control derives no role.
enum CommunityJoinState {
  join,

  /// A private community the viewer may ask to join.
  request,

  /// The viewer asked to join a private community; not answered yet.
  requested,
  joined,
  banned,
}

/// Asks before leaving the community called [name], or before taking back the
/// request to join it ([withdraw]).
Future<bool> confirmLeaveCommunity(
  BuildContext context, {
  required String name,
  required bool withdraw,
}) => showAppAlertConfirm(
  context,
  title: withdraw ? 'Withdraw your request to join $name?' : 'Leave $name?',
  message: withdraw
      ? 'You can ask again later.'
      : 'Its posts will stop showing up in your communities.',
  confirmLabel: withdraw ? 'Withdraw' : 'Leave',
  destructive: true,
);

/// The spoken and shown text for a banned viewer (the plan's wording).
const kCommunityBannedText = "You can't join this community";

/// The one Join / Joined / Banned control of a community, shared by the
/// directory rows and the community header.
///
/// - [CommunityJoinState.join]: the strong "Join" pill.
/// - [CommunityJoinState.joined]: an outlined "Joined" pill; with [onLeave] it
///   is a button (the header's Leave), without it it is inert (a row whose
///   Join is still in flight, or a row that is not the place to leave).
/// - [CommunityJoinState.banned]: muted text, not a button. [compact] shortens
///   it to "Banned" for a row (the spoken label stays the full sentence).
///
/// [name] makes the spoken labels unique in a list ("Join Chess club").
class CommunityJoinControl extends StatelessWidget {
  const CommunityJoinControl({
    super.key,
    required this.state,
    required this.name,
    this.onJoin,
    this.onLeave,
    this.busy = false,
    this.compact = false,
  });

  final CommunityJoinState state;
  final String name;
  final VoidCallback? onJoin;
  final VoidCallback? onLeave;

  /// A call is in flight: the control ignores taps.
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    switch (state) {
      case CommunityJoinState.join:
      case CommunityJoinState.request:
        final enabled = !busy && onJoin != null;
        final request = state == CommunityJoinState.request;
        return Semantics(
          button: true,
          enabled: enabled,
          label: request ? 'Request to join $name' : 'Join $name',
          excludeSemantics: true,
          onTap: enabled ? onJoin : null,
          // dz.css `.btn.navy.sm` (R10).
          child: AppPillButton(
            label: request ? 'Request' : 'Join',
            icon: request ? DzIcons.lock : null,
            compact: true,
            variant: AppButtonVariant.navy,
            onPressed: enabled ? onJoin : null,
          ),
        );
      case CommunityJoinState.requested:
        final tappable = onLeave != null && !busy;
        return Semantics(
          button: onLeave != null,
          enabled: tappable,
          label: onLeave != null
              ? 'Requested to join $name, withdraw'
              : 'Requested to join $name',
          excludeSemantics: true,
          onTap: tappable ? onLeave : null,
          child: AppPillButton(
            label: 'Requested',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: tappable ? onLeave : null,
          ),
        );
      case CommunityJoinState.joined:
        final tappable = onLeave != null && !busy;
        // dz.css `.btn.outline.sm`: the shared compact pill, so a tap
        // anywhere in its 48 dp box is the pill's (it was a 36 dp
        // shrink-wrapped OutlinedButton in a 48 dp box that only the 36 dp
        // took taps in). The spoken label stays this node's.
        return Semantics(
          button: onLeave != null,
          enabled: tappable,
          label: onLeave != null ? 'Joined $name, leave' : 'Joined $name',
          excludeSemantics: true,
          onTap: tappable ? onLeave : null,
          child: AppPillButton(
            label: 'Joined',
            compact: true,
            variant: AppButtonVariant.outline,
            onPressed: tappable ? onLeave : null,
          ),
        );
      case CommunityJoinState.banned:
        return Semantics(
          label: kCommunityBannedText,
          excludeSemantics: true,
          child: Text(
            compact ? 'Banned' : kCommunityBannedText,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        );
    }
  }
}
