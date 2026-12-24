import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import 'chat_row_actions.dart';
import 'inbox_controls.dart' show InboxCountBadge;

/// The unread count pill: electric teal (`AppPalette.teal`, #12B8A6) with
/// deep-navy digits, about 7.5:1 contrast in both themes.
const Color kInboxUnreadFill = AppPalette.teal;
const Color kInboxUnreadInk = AppPalette.navyDeep;

/// One row of the Messages inbox, the same for a one-to-one chat and a
/// group (WhatsApp and Telegram parity): the same height, padding, avatar
/// diameter, type and alignment for both.
///
/// ```
/// [avatar]  Title (+ tick)                     10:42 AM
///           Alex: See you at 6        [muted] [pin] (3)
/// ```
///
/// - The avatar is the photo when there is one, else a tinted monogram of
///   [title] at the same diameter.
/// - The time sits right-aligned on the title row; it turns accent while the
///   row is unread.
/// - The subtitle is one line with an ellipsis; the unread pill and the
///   muted and pinned markers sit at its end.
/// - One reader stop: "title, tick, spoken parts, subtitle, time, N unread,
///   muted, pinned". With no [onTap] the row is drawn but is not a button.
/// - [selected] marks the conversation open beside the list (band B).
class InboxChatRow extends StatelessWidget {
  const InboxChatRow({
    super.key,
    required this.title,
    required this.avatarUrl,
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
    this.phoneInbox = false,
    this.menu,
    this.onTap,
  });

  /// The contact's or the group's name.
  final String title;

  /// The photo; empty draws the monogram.
  final String avatarUrl;

  /// The clock [time] is drawn against (injected, never read here).
  final DateTime now;

  /// The last activity; null draws no time.
  final DateTime? time;
  final String subtitle;

  /// How many lines [title] and [subtitle] may take; with more than one the
  /// avatar stands at the top.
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

  /// The phone inbox's look (pearl surface, heavier names); identical for
  /// both row types.
  final bool phoneInbox;

  /// The row's menu ([OrganizedChatRow]): its actions for a screen reader and
  /// the button of a mouse.
  final ChatRowMenu? menu;
  final VoidCallback? onTap;

  /// The unread pill.
  /// The right-aligned time on the title row.
  static const timeKey = ValueKey('inbox-time');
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
    final lightInbox = phoneInbox && theme.brightness == Brightness.light;
    final ink = lightInbox ? AppPalette.navy : colors.onSurface;
    // The name's style, which its verified tick follows.
    final nameStyle = phoneInbox
        ? theme.textTheme.bodyLarge?.copyWith(
            fontSize: AppFontSize.row,
            fontWeight: FontWeight.w700,
            color: ink,
          )
        : theme.textTheme.titleSmall;
    final secondary = lightInbox
        ? AppPalette.mutedOnLight
        : colors.onSurfaceVariant;
    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      color: unread ? context.appColors.accentText : secondary,
      fontSize: phoneInbox ? 13 : null,
      fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
    );
    final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? AppMessagesLayout.phoneGutter
        : AppMessagesLayout.wideGutter;
    final markerColor = secondary;

    final row = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSize.listRow),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: phoneInbox ? 16 : gutter,
            vertical: phoneInbox ? 10 : AppMessagesLayout.rowPaddingV,
          ),
          child: Row(
            crossAxisAlignment: lines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              AppAvatar(
                url: avatarUrl,
                radius: phoneInbox ? 26 : AppMessagesLayout.avatar / 2,
                fallbackFontSize: phoneInbox ? 17 : null,
                fallbackTint: phoneInbox ? avatarTint(context, title) : null,
                name: title,
              ),
              SizedBox(width: phoneInbox ? 14 : AppMessagesLayout.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        // The name gives way first; the tick after it stays.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: lines,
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
                            ],
                          ),
                        ),
                        if (shortTime.isNotEmpty) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            shortTime,
                            key: timeKey,
                            maxLines: 1,
                            style: timeStyle,
                          ),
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
                              fontSize: phoneInbox ? 14 : null,
                              fontWeight: unread
                                  ? (phoneInbox
                                        ? FontWeight.w600
                                        : FontWeight.w700)
                                  : (phoneInbox ? FontWeight.w400 : null),
                            ),
                          ),
                        ),
                        if (muted) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Icon(
                            Icons.notifications_off_outlined,
                            key: mutedMarkerKey,
                            size: AppIconSize.sm,
                            color: markerColor,
                          ),
                        ],
                        if (pinned) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Icon(
                            Icons.push_pin_outlined,
                            key: pinnedMarkerKey,
                            size: AppIconSize.sm,
                            color: markerColor,
                          ),
                        ],
                        if (unread) ...[
                          const SizedBox(width: AppSpacing.sm),
                          InboxCountBadge(
                            key: unreadBadgeKey,
                            count: unreadCount,
                            size: 20,
                            fill: kInboxUnreadFill,
                            ink: kInboxUnreadInk,
                          ),
                        ],
                        if (menu?.more != null) ...[
                          const SizedBox(width: AppSpacing.sm),
                          menu!.more!,
                        ],
                      ],
                    ),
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
