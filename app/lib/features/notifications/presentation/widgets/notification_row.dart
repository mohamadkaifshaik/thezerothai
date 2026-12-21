import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/post/card/post_card.dart'
    show postCardGutterOf;
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/display/app_tile_icon.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../domain/notification_location.dart';

/// "Alice followed you", "Alice and 2 others liked your post": the action
/// text after the actor's name, and the whole sentence for semantics.
String notificationAction(pb.Notification n) {
  final others = n.actorCount > 1 ? n.actorCount - 1 : 0;
  final subject = others == 0
      ? ''
      : (others == 1 ? ' and 1 other' : ' and $others others');
  return '$subject ${_notificationVerb(n.type)}';
}

String _notificationVerb(NotificationType type) => switch (type) {
  NotificationType.NOTIFICATION_TYPE_FOLLOW => 'followed you',
  NotificationType.NOTIFICATION_TYPE_MENTION => 'mentioned you',
  NotificationType.NOTIFICATION_TYPE_REPLY => 'replied to your post',
  NotificationType.NOTIFICATION_TYPE_LIKE => 'liked your post',
  NotificationType.NOTIFICATION_TYPE_REPOST => 'reposted your post',
  NotificationType.NOTIFICATION_TYPE_QUOTE => 'quoted your post',
  NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST =>
    'requested to follow you',
  NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED =>
    'accepted your follow request',
  NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST =>
    'asked to join your plan',
  NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED =>
    'accepted you into their plan',
  NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED =>
    'cancelled a plan you joined',
  NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED =>
    'changed a plan you joined',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_BANNED =>
    'banned you from a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_UNBANNED =>
    'lifted your ban from a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED =>
    'made you a moderator of a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED =>
    'removed you as a moderator of a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_REMOVED =>
    'removed you from a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER =>
    'made you the owner of a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST =>
    'asked to join a private community you moderate',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED =>
    'approved your request to join a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED =>
    'approved your post in a community',
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED =>
    "didn't approve your post in a community",
  _ => 'interacted with you',
};

IconData notificationIcon(NotificationType type) => switch (type) {
  NotificationType.NOTIFICATION_TYPE_FOLLOW => Icons.person_add_alt_outlined,
  NotificationType.NOTIFICATION_TYPE_MENTION => Icons.alternate_email,
  NotificationType.NOTIFICATION_TYPE_REPLY => Icons.chat_bubble_outline,
  NotificationType.NOTIFICATION_TYPE_LIKE => Icons.favorite_border,
  NotificationType.NOTIFICATION_TYPE_REPOST => Icons.repeat,
  NotificationType.NOTIFICATION_TYPE_QUOTE => Icons.format_quote,
  NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST =>
    Icons.person_add_alt_outlined,
  NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED =>
    Icons.how_to_reg_outlined,
  NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST => Icons.event_outlined,
  NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED =>
    Icons.how_to_reg_outlined,
  NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED =>
    Icons.event_busy_outlined,
  NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED =>
    Icons.edit_calendar_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_BANNED => Icons.block_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_UNBANNED =>
    Icons.groups_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED =>
    Icons.shield_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED =>
    Icons.remove_moderator_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_REMOVED =>
    Icons.person_remove_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER => Icons.swap_horiz,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST =>
    Icons.how_to_reg_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED =>
    Icons.groups_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED =>
    Icons.fact_check_outlined,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED =>
    Icons.block_outlined,
  _ => Icons.notifications_none,
};

/// Whether [type] belongs to the Mentions tab (mentions and replies to you).
bool isMentionType(NotificationType type) =>
    type == NotificationType.NOTIFICATION_TYPE_MENTION ||
    type == NotificationType.NOTIFICATION_TYPE_REPLY;

/// Whether [type] belongs to the Plans tab (F15): every plan (beacon) type.
bool isPlanType(NotificationType type) =>
    type == NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST ||
    type == NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED ||
    type == NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED ||
    type == NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED;

/// Whether [type] is one of the community types (ban, unban, removal,
/// moderator added or removed, owner): the row opens the community.
bool isCommunityType(NotificationType type) =>
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_BANNED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_UNBANNED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_REMOVED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED ||
    type == NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED;

/// Lines of "Name action" a row shows before it ends in an ellipsis.
const kNotificationTextLines = 3;

const double _kRowVertical = 14;
const double _kTileGap = 14;
const double _kActorAvatar = 30;

/// On phones the event tile and time flank the sentence and optional excerpt.
/// Wider layouts show the actor's avatar and place the time below the action.
/// The row announces unread state and keeps [action] independently focusable.
class NotificationRow extends StatelessWidget {
  const NotificationRow({
    super.key,
    required this.notification,
    required this.unread,
    required this.now,
    required this.onTap,
    this.action,
    this.subjectText,
  });

  final pb.Notification notification;
  final bool unread;
  final DateTime now;
  final VoidCallback onTap;

  /// A live plan title or post excerpt resolved by the list.
  final String? subjectText;

  /// A control on its own line under the sentence (F14's Follow back);
  /// nothing when null.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final actor = applyUserSummaryOverlay(
      notification.actor,
      watchUserSummary(context, notification.actor.userId),
    );
    final actors = [
      for (final a in notification.actors)
        applyUserSummaryOverlay(a, watchUserSummary(context, a.userId)),
    ];
    final name = actor.displayName.isEmpty
        ? '@${actor.handle}'
        : actor.displayName;
    final created = notification.hasCreatedAt()
        ? notification.createdAt.toDateTime()
        : null;
    final shortTime = created == null
        ? ''
        : phone
        ? _phoneTime(created, now)
        : formatRelativeTime(created, now);
    final spokenTime = created == null
        ? ''
        : formatRelativeTimeSpoken(created, now);
    // The tick of the subject actor (the first named one of a grouped row).
    final verified = verifiedKindOf(
      brand: actor.verified,
      subscriber: actor.subscriptionVerified,
    );
    final others = notification.actorCount - 1;
    // What follows the name in the subject: the phone row names the others
    // here, the wider rows in [verb].
    final subjectTail = !phone || others <= 0
        ? ''
        : others == 1
        ? ' and 1 other'
        : ' and $others others';
    final details = subjectText;
    final type = notification.type;
    final verb = !phone
        ? notificationAction(notification)
        : ' ${switch (type) {
            NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST when details != null => 'asked to join $details',
            NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED when details != null => 'accepted your request for $details',
            _ => _notificationVerb(type),
          }}';
    final excerpt = phone && !isPlanType(type) ? details : null;
    // The tick's own node is excluded with the sentence: it is said here,
    // after the name.
    final spokenName = verified == null ? name : '$name, ${verified.label},';
    final label = [
      '$spokenName$subjectTail$verb',
      ?excerpt,
      if (notification.actorCount > 1 && notification.actors.length > 1)
        notification.actors
            .map((a) => a.displayName.isEmpty ? '@${a.handle}' : a.displayName)
            .join(', '),
      if (spokenTime.isNotEmpty) spokenTime,
      if (unread) 'unread',
    ].join(', ');
    final action = this.action;
    final body = phone
        ? AppTextStyles.dzBodyReply(theme)
        : theme.textTheme.bodyLarge;

    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: unread
            ? (Theme.of(context).brightness == Brightness.light
                  ? AppPalette.notificationUnreadLight
                  : colors.primary.withValues(alpha: AppOpacity.rowTint))
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: AppTapAreaHost(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: phone ? AppSpacing.md : postCardGutterOf(context),
                vertical: phone ? AppSpacing.smd : _kRowVertical,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: phone ? AppSpacing.smd : 0,
                children: [
                  if (phone)
                    _PhoneNotificationIcon(type: type)
                  else
                    AppTileIcon(
                      icon: notificationIcon(type),
                      size: AppIconSize.xl,
                    ),
                  if (!phone) const SizedBox(width: _kTileGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!phone)
                          ExcludeSemantics(
                            child:
                                notification.actorCount > 1 &&
                                    notification.actors.isNotEmpty
                                // A grouped row: up to 3 of the newest actors,
                                // overlapped (the stack is not in the mocks).
                                ? AppAvatarStack(
                                    key: const ValueKey(
                                      'notification-avatar-stack',
                                    ),
                                    size: AppAvatarSize.sm,
                                    maxVisible: 3,
                                    total: notification.actors.length,
                                    items: [
                                      for (final a in actors)
                                        AppAvatarStackItem(
                                          url: a.avatarUrl,
                                          name: a.displayName.isEmpty
                                              ? '@${a.handle}'
                                              : a.displayName,
                                        ),
                                    ],
                                  )
                                : AppAvatar(
                                    url: actor.avatarUrl,
                                    radius: _kActorAvatar / 2,
                                    name: actor.displayName.isEmpty
                                        ? actor.handle
                                        : actor.displayName,
                                  ),
                          ),
                        if (!phone) const SizedBox(height: AppSpacing.sm),
                        ExcludeSemantics(
                          child: Text.rich(
                            maxLines: kNotificationTextLines,
                            overflow: TextOverflow.ellipsis,
                            TextSpan(
                              children: [
                                TextSpan(
                                  style: body?.copyWith(
                                    fontWeight: !phone && unread
                                        ? FontWeight.w800
                                        : FontWeight.w700,
                                  ),
                                  children: [
                                    TextSpan(text: name),
                                    if (verified != null)
                                      WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                start: AppSpacing.xs,
                                              ),
                                          child: VerifiedBadge(
                                            kind: verified,
                                            nameStyle: body,
                                            inTextSpan: true,
                                          ),
                                        ),
                                      ),
                                    if (subjectTail.isNotEmpty)
                                      TextSpan(text: subjectTail),
                                  ],
                                ),
                                TextSpan(
                                  text: verb,
                                  style: body?.copyWith(
                                    fontWeight: phone
                                        ? FontWeight.w400
                                        : unread
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (excerpt != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          ExcludeSemantics(
                            child: Text(
                              excerpt,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.dzSubtitle(theme)
                                  .copyWith(height: 17 / 14),
                            ),
                          ),
                        ],
                        if (action != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          action,
                        ],
                        if (!phone && (shortTime.isNotEmpty || unread)) ...[
                          const SizedBox(height: AppSpacing.xs),
                          ExcludeSemantics(
                            child: Row(
                              children: [
                                if (unread) ...[
                                  // Not by colour alone: a dot (and a bolder
                                  // name) also mark an unread row.
                                  const AppUnreadDot(
                                    key: ValueKey('notification-unread-dot'),
                                    semanticsLabel: 'Unread',
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                ],
                                if (shortTime.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      shortTime,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (phone && shortTime.isNotEmpty)
                    ExcludeSemantics(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width / 4,
                        ),
                        child: Text(
                          shortTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.dzMeta(theme)
                              .copyWith(height: 16 / 13),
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

String _phoneTime(DateTime time, DateTime now) {
  if (now.difference(time).inHours < 24) return formatRelativeTime(time, now);
  final local = time.toLocal();
  final today = now.toLocal();
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (DateUtils.isSameDay(local, yesterday)) return 'Yesterday';
  return local.year == today.year
      ? DateFormat.MMMd().format(local)
      : DateFormat.yMMMd().format(local);
}

class _PhoneNotificationIcon extends StatelessWidget {
  const _PhoneNotificationIcon({required this.type});

  final NotificationType type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, fill, ink) = switch (type) {
      _ when isPlanType(type) => (
        DzIcons.notificationPlan,
        AppPalette.notificationPlanTile,
        AppPalette.tealText,
      ),
      _ when isCommunityType(type) => (
        DzIcons.shield,
        AppPalette.notificationFollowTile,
        AppPalette.notificationFollowInk,
      ),
      NotificationType.NOTIFICATION_TYPE_LIKE => (
        DzIcons.like,
        AppPalette.notificationLikeTile,
        AppPalette.notificationLikeInk,
      ),
      NotificationType.NOTIFICATION_TYPE_FOLLOW ||
      NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST ||
      NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED => (
        DzIcons.notificationFollow,
        AppPalette.notificationFollowTile,
        AppPalette.notificationFollowInk,
      ),
      NotificationType.NOTIFICATION_TYPE_REPOST => (
        DzIcons.repost,
        AppPalette.notificationReplyTile,
        AppPalette.notificationReplyInk,
      ),
      NotificationType.NOTIFICATION_TYPE_UNSPECIFIED => (
        DzIcons.bell,
        AppPalette.notificationReplyTile,
        AppPalette.notificationReplyInk,
      ),
      _ => (
        DzIcons.reply,
        AppPalette.notificationReplyTile,
        AppPalette.notificationReplyInk,
      ),
    };
    final dark = theme.brightness == Brightness.dark;
    return AppTileIcon.dz(
      dzIcon: icon,
      glyphSize: 20,
      background: dark ? theme.colorScheme.surfaceContainerHigh : fill,
      foreground: dark ? theme.colorScheme.onSurface : ink,
    );
  }
}

/// The `type` string of [type] that [notificationLocation] and the push data
/// use (`follow`, `follow_request`, `follow_accepted`, the plan and community
/// types), else empty.
String notificationTypeWire(NotificationType type) => switch (type) {
  NotificationType.NOTIFICATION_TYPE_FOLLOW => kNotificationTypeFollow,
  NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST =>
    kNotificationTypeFollowRequest,
  NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED =>
    kNotificationTypeFollowAccepted,
  NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST =>
    kNotificationTypeBeaconRequest,
  NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED =>
    kNotificationTypeBeaconAccepted,
  NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED =>
    kNotificationTypeBeaconCancelled,
  NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED =>
    kNotificationTypeBeaconUpdated,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_BANNED =>
    kNotificationTypeCommunityBanned,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_UNBANNED =>
    kNotificationTypeCommunityUnbanned,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED =>
    kNotificationTypeCommunityModeratorAdded,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED =>
    kNotificationTypeCommunityModeratorRemoved,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_REMOVED =>
    kNotificationTypeCommunityRemoved,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_OWNER =>
    kNotificationTypeCommunityOwner,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST =>
    kNotificationTypeCommunityJoinRequest,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED =>
    kNotificationTypeCommunityJoinApproved,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED =>
    kNotificationTypeCommunityPostApproved,
  NotificationType.NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED =>
    kNotificationTypeCommunityPostDeclined,
  _ => '',
};
