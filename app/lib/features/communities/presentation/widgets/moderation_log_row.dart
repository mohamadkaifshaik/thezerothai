import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/communities/v1/communities.pbenum.dart'
    show ModerationLogAction;
import '../../../../shared/format/relative_time.dart';
import '../../../lists/presentation/widgets/list_unavailable_view.dart'
    show kListOutlinedButtonStyle;
import 'community_directory_phone.dart';

/// "@mod removed a post" for one log entry. A deleted actor or target
/// reads "Deleted account"; an action this build does not know reads
/// "Moderation action". The log never names a post's author.
String moderationLogSentence(pb.ModerationLogEntry e) =>
    moderationLogSegments(e).map((s) => s.$1).join();

/// [moderationLogSentence] in pieces: each is its text and whether it is a
/// name (drawn bold, as the design's `<b>`).
List<(String, bool)> moderationLogSegments(
  pb.ModerationLogEntry e, {
  bool displayName = false,
}) {
  // No actor and not deleted: the platform acted (the `_platform` marker).
  // It reads as the platform, never as a person.
  final actor = e.actorDeleted
      ? 'Deleted account'
      : (e.hasActor()
            ? (displayName && e.actor.displayName.isNotEmpty
                  ? e.actor.displayName
                  : e.actor.handle.isNotEmpty
                  ? '@${e.actor.handle}'
                  : 'A moderator')
            : 'The platform');
  final target = e.targetDeleted
      ? 'Deleted account'
      : (e.hasTarget() && e.target.handle.isNotEmpty
            ? '@${e.target.handle}'
            : 'a member');
  return switch (e.action) {
    ModerationLogAction.MODERATION_LOG_ACTION_HIDE => [
      (actor, true),
      (' removed a post', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_RESTORE => [
      (actor, true),
      (' restored a post', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_BAN => [
      (actor, true),
      (' banned ', false),
      (target, !displayName),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_UNBAN => [
      (actor, true),
      (' unbanned ', false),
      (target, !displayName),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_MAKE_MODERATOR => [
      (actor, true),
      (' made ', false),
      (target, !displayName),
      (' a moderator', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_REMOVE_MODERATOR => [
      (actor, true),
      (' removed ', false),
      (target, !displayName),
      (' as moderator', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_EDIT => [
      (actor, true),
      (' edited the Community', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_MODERATOR_LEFT => [
      (actor, true),
      (' left as moderator', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_OWNER_HANDOVER =>
      e.hasTarget() || e.targetDeleted
          ? [('Ownership moved to ', false), (target, !displayName)]
          : [('The Community was archived', false)],
    ModerationLogAction.MODERATION_LOG_ACTION_REMOVE_MEMBER => [
      (actor, true),
      (' removed ', false),
      (target, !displayName),
      (' from the Community', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_PIN => [
      (actor, true),
      (' pinned a post', false),
    ],
    ModerationLogAction.MODERATION_LOG_ACTION_UNPIN => [
      (actor, true),
      (' unpinned a post', false),
    ],
    _ => [('Moderation action', false)],
  };
}

/// The decorative tile glyph of a log entry's action (R10, the design's
/// 40 dp mark beside each entry).
IconData moderationLogIcon(ModerationLogAction action) => switch (action) {
  ModerationLogAction.MODERATION_LOG_ACTION_HIDE =>
    Icons.visibility_off_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_RESTORE =>
    Icons.visibility_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_BAN => Icons.block,
  ModerationLogAction.MODERATION_LOG_ACTION_UNBAN => Icons.how_to_reg_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_MAKE_MODERATOR =>
    Icons.shield_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_REMOVE_MODERATOR =>
    Icons.remove_moderator_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_EDIT => Icons.edit_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_MODERATOR_LEFT => Icons.logout,
  ModerationLogAction.MODERATION_LOG_ACTION_OWNER_HANDOVER => Icons.swap_horiz,
  ModerationLogAction.MODERATION_LOG_ACTION_REMOVE_MEMBER =>
    Icons.person_remove_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_PIN => Icons.push_pin_outlined,
  ModerationLogAction.MODERATION_LOG_ACTION_UNPIN => Icons.push_pin_outlined,
  _ => Icons.shield_outlined,
};

/// The row's side padding (dz `14px 20px`).
const kModerationLogInset = 20.0;

/// The log entry tile's size (the design's 40 dp mark).
const kModerationLogTileSize = 40.0;

/// One moderation-log entry: an action tile, the sentence, a muted time,
/// and for a HIDE entry a Restore button (or "Restored"), over a hairline
/// (R10). A custom row (no `ListTile`). [now] is injected so the time is
/// deterministic.
class ModerationLogRow extends StatelessWidget {
  const ModerationLogRow({
    super.key,
    required this.entry,
    required this.now,
    this.onRestore,
    this.restored = false,
    this.busy = false,
    this.compact = false,
  });

  final pb.ModerationLogEntry entry;
  final DateTime now;

  /// Null hides the Restore button.
  final VoidCallback? onRestore;

  /// The post was restored from this screen: shows "Restored" instead.
  final bool restored;
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) return _buildCompact(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final sentence = moderationLogSentence(entry);
    final at = entry.hasAt() ? entry.at.toDateTime() : null;
    final time = at == null ? '' : formatRelativeTime(at, now);
    final spoken = at == null ? '' : formatRelativeTimeSpoken(at, now);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kModerationLogInset,
          vertical: AppSpacing.smd + 2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // dz: a 40 dp tile, 14 dp radius, navy at 6 %, a 20 dp glyph.
            ExcludeSemantics(
              child: Container(
                key: const ValueKey('moderation-log-tile'),
                width: kModerationLogTileSize,
                height: kModerationLogTileSize,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(AppRadius.tile),
                ),
                child: Icon(
                  moderationLogIcon(entry.action),
                  size: AppIconSize.md,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.smd + 2),
            Expanded(
              child: Semantics(
                label: spoken.isEmpty ? sentence : '$sentence, $spoken',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The names in bold (the design's `<b>`).
                    Text.rich(
                      TextSpan(
                        children: [
                          for (final (text, name) in moderationLogSegments(
                            entry,
                          ))
                            TextSpan(
                              text: text,
                              style: name
                                  ? const TextStyle(fontWeight: FontWeight.w700)
                                  : null,
                            ),
                        ],
                      ),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                    if (time.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        time,
                        // dz: 12 w500, muted.
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (restored)
              Text(
                'Restored',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              )
            else if (onRestore != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Semantics(
                button: true,
                label: 'Restore post',
                excludeSemantics: true,
                onTap: busy ? null : onRestore,
                child: OutlinedButton(
                  style: kListOutlinedButtonStyle,
                  onPressed: busy ? null : onRestore,
                  child: const Text('Restore'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompact(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final segments = moderationLogSegments(entry, displayName: true);
    final at = entry.hasAt() ? entry.at.toDateTime().toLocal() : null;
    final today = at != null && DateUtils.isSameDay(at, now.toLocal());
    final timestamp = at == null
        ? ''
        : today
        ? 'Today, ${DateFormat.jm().format(at)}'
        : DateFormat.MMMd().format(at);
    final (glyph, fill, ink) = switch (entry.action) {
      ModerationLogAction.MODERATION_LOG_ACTION_HIDE => (
        const DzIconData([DzPathShape('M4 7h16M6 7l1 13h10l1-13M9 7V4h6v3')]),
        AppPalette.dangerSurfaceLight,
        AppPalette.danger,
      ),
      ModerationLogAction.MODERATION_LOG_ACTION_BAN => (
        const DzIconData([
          DzPathShape(
            'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM5.6 18.4L18.4 5.6',
          ),
        ]),
        AppPalette.dangerSurfaceLight,
        AppPalette.danger,
      ),
      ModerationLogAction.MODERATION_LOG_ACTION_MAKE_MODERATOR ||
      ModerationLogAction.MODERATION_LOG_ACTION_REMOVE_MODERATOR => (
        DzIcons.shield,
        AppPalette.notificationPlanTile,
        AppPalette.tealText,
      ),
      ModerationLogAction.MODERATION_LOG_ACTION_RESTORE => (
        const DzIconData([DzPathShape('M3 12a9 9 0 1 0 3-6.7M3 4v5h5')]),
        AppPalette.lightContainerHigh,
        AppPalette.text2,
      ),
      _ => (null, AppPalette.lightContainerHigh, AppPalette.text2),
    };
    final light = theme.brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: communityDirectoryRule(context)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              key: const ValueKey('moderation-log-tile'),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                color: light ? fill : scheme.surfaceContainerHighest,
              ),
              alignment: Alignment.center,
              child: glyph == null
                  ? Icon(
                      moderationLogIcon(entry.action),
                      size: 18,
                      color: light ? ink : scheme.onSurface,
                    )
                  : DzIcon(
                      glyph,
                      size: 18,
                      strokeWidth: 2,
                      color: light ? ink : scheme.onSurface,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        for (final (text, name) in segments)
                          TextSpan(
                            text: text,
                            style: name
                                ? const TextStyle(fontWeight: FontWeight.w700)
                                : null,
                          ),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: AppFontSize.label,
                      height: 20 / 14,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0,
                    ),
                  ),
                  if (timestamp.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      timestamp,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: AppFontSize.caption,
                        height: 15 / 12,
                        letterSpacing: 0,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (restored)
                    Text('Restored', style: theme.textTheme.bodySmall)
                  else if (onRestore != null)
                    OutlinedButton(
                      style: kListOutlinedButtonStyle,
                      onPressed: busy ? null : onRestore,
                      child: const Text('Restore'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
