import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import 'chat_row_actions.dart';

/// One row of the Messages inbox, the same for a one-to-one chat and a
/// group (WhatsApp and Telegram parity): the same height, padding, avatar
/// diameter, type and alignment for both.
///
/// ```
/// [avatar]  Title (+ tick) [pin] [muted]       10:42 AM
///           Alex: See you at 6                      (3)
/// ```
///
/// - The avatar is the photo when there is one, else a tinted monogram of
///   [title] at the same diameter; a group draws its own [picture].
/// - The time sits right-aligned on the title row; it turns accent while the
///   row is unread.
/// - The name is shown whole, over two lines when it needs them. The
///   subtitle is one line with an ellipsis; the unread pill sits at its end.
/// - One reader stop: "title, tick, spoken parts, subtitle, time, N unread,
///   muted, pinned". With no [onTap] the row is drawn but is not a button.
/// - [selected] marks the conversation open beside the list (band B).
class InboxChatRow extends StatelessWidget {
  const InboxChatRow({
    super.key,
    required this.title,
    this.avatarUrl = '',
    this.picture,
    required this.now,
    this.time,
    this.subtitle = '',
    this.lines = 1,
    this.note,
    this.unreadCount = 0,
    this.muted = false,
    this.pinned = false,
    this.verified,
    this.spokenParts = const [],
    this.selected = false,
    this.menu,
    this.onTap,
  });

  /// The contact's or the group's name.
  final String title;

  /// The photo; empty draws the monogram.
  final String avatarUrl;

  /// In place of the avatar, [AppMessagesLayout.avatar] wide.
  final Widget? picture;

  /// The clock [time] is drawn against (injected, never read here).
  final DateTime now;

  /// The last activity; null draws no time.
  final DateTime? time;
  final String subtitle;

  /// How many lines [subtitle] may take; with more than one the avatar stands
  /// at the top.
  final int lines;

  /// A line under the subtitle: how you know a person who writes for the
  /// first time.
  final String? note;
  final int unreadCount;
  final bool muted;
  final bool pinned;
  final VerifiedKind? verified;

  /// Said after the name (a handle, "group"), never drawn.
  final List<String> spokenParts;
  final bool selected;

  /// The row's menu ([OrganizedChatRow]): its actions for a screen reader and
  /// the button of a mouse.
  final ChatRowMenu? menu;
  final VoidCallback? onTap;

  /// The right-aligned time on the title row.
  static const timeKey = ValueKey('inbox-time');

  /// The unread pill.
  static const unreadBadgeKey = ValueKey('inbox-unread-badge');

  /// The muted marker.
  static const mutedMarkerKey = ValueKey('inbox-muted-marker');

  /// The pinned marker.
  static const pinnedMarkerKey = ValueKey('inbox-pinned-marker');

  static const _avatarTints = [
    AppPalette.communityAvatarPurple,
    AppPalette.communityAvatarBlue,
    AppPalette.navy,
    AppPalette.tealText,
  ];

  /// The colour behind the initials of a chat called [title] without a photo.
  static Color avatarTint(BuildContext context, String title) {
    final tint =
        _avatarTints[avatarTintIndex(title, tintCount: _avatarTints.length)];
    final theme = Theme.of(context);
    // Navy is the page itself in the dark theme.
    return tint == AppPalette.navy && theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerHighest
        : tint;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unread = unreadCount > 0;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final at = time;
    final shortTime = at == null
        ? ''
        : formatInboxTime(at, now, use24Hour: use24Hour);
    final spokenTime = at == null
        ? ''
        : formatInboxTimeSpoken(at, now, use24Hour: use24Hour);
    final label = [
      title,
      ?verified?.label,
      ...spokenParts,
      if (subtitle.isNotEmpty) subtitle,
      ?note,
      if (spokenTime.isNotEmpty) spokenTime,
      if (unread) '$unreadCount unread',
      if (muted) 'muted',
      if (pinned) 'pinned',
    ].join(', ');
    final ink = colors.onSurface;
    final secondary = colors.onSurfaceVariant;
    // The name's style, which its verified tick follows.
    final nameStyle = theme.textTheme.bodyLarge?.copyWith(
      fontSize: AppFontSize.row,
      height: 21 / AppFontSize.row,
      fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
      color: ink,
    );
    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      color: unread ? context.appColors.accentText : secondary,
      fontSize: 13,
      fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
    );
    // At large text the time leaves the name its whole line.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final timeText = shortTime.isEmpty
        ? null
        : Text(shortTime, key: timeKey, maxLines: 1, style: timeStyle);
    Widget marker(Key key, IconData icon) => Padding(
      key: key,
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: Icon(icon, size: AppIconSize.sm, color: secondary),
    );

    final row = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSize.listRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppMessagesLayout.gutter,
            vertical: AppMessagesLayout.rowPaddingV,
          ),
          child: Row(
            crossAxisAlignment: lines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              picture ??
                  AppAvatar(
                    url: avatarUrl,
                    radius: AppMessagesLayout.avatar / 2,
                    fallbackTint: avatarTint(context, title),
                    name: title,
                  ),
              const SizedBox(width: AppMessagesLayout.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        // The name wraps before the marks after it move.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: large ? 4 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: nameStyle,
                                ),
                              ),
                              if (verified != null) ...[
                                const SizedBox(width: AppSpacing.xs),
                                VerifiedBadge(
                                  kind: verified!,
                                  nameStyle: nameStyle,
                                ),
                              ],
                              if (pinned)
                                marker(
                                  pinnedMarkerKey,
                                  Icons.push_pin_outlined,
                                ),
                              if (muted)
                                marker(
                                  mutedMarkerKey,
                                  Icons.notifications_off_outlined,
                                ),
                            ],
                          ),
                        ),
                        if (timeText != null && !large) ...[
                          const SizedBox(width: AppSpacing.sm),
                          timeText,
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    // Always drawn, so both row types keep one height.
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: unread ? ink : secondary,
                              fontSize: 14,
                              height: 20 / 14,
                              fontWeight: unread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: AppSpacing.sm),
                          _UnreadCount(unreadCount, key: unreadBadgeKey),
                        ],
                        if (menu?.more != null) ...[
                          const SizedBox(width: AppSpacing.sm),
                          menu!.more!,
                        ],
                      ],
                    ),
                    if (large) ?timeText,
                    if (note case final note?) ...[
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: secondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected ? true : null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      customSemanticsActions: {
        for (final MapEntry(:key, :value)
            in menu?.semantics.entries ??
                const <MapEntry<String, VoidCallback>>[])
          CustomSemanticsAction(label: key): value,
      },
      child: selected
          ? Material(color: context.appColors.selectedRow, child: row)
          : row,
    );
  }
}

class _UnreadCount extends StatelessWidget {
  const _UnreadCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: context.appColors.accentText,
      shape: const StadiumBorder(),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.surface,
      ),
    ),
  );
}
