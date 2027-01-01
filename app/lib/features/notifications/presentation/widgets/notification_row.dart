import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/display/app_icon_disc.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../beacons/domain/beacon_labels.dart';
import '../../../beacons/presentation/beacon_icons.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../domain/notification_lines.dart';
import '../../domain/notification_location.dart';
import '../notification_subjects.dart';

/// What [type] did, after the person's name; [many] when several people did.
String _verb(NotificationType type, {required bool many}) => switch (type) {
  NotificationType.NOTIFICATION_TYPE_FOLLOW => 'followed you',
  NotificationType.NOTIFICATION_TYPE_MENTION => 'mentioned you',
  NotificationType.NOTIFICATION_TYPE_REPLY => 'replied to you',
  NotificationType.NOTIFICATION_TYPE_LIKE => 'liked your post',
  NotificationType.NOTIFICATION_TYPE_REPOST => 'reposted your post',
  NotificationType.NOTIFICATION_TYPE_QUOTE => 'quoted your post',
  NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST =>
    many ? 'want to follow you' : 'wants to follow you',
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

/// What happened to the reader where nobody did it alone (the Full Story
/// types): the bold start of the sentence and the rest, or null.
(String, String)? _happened(pb.Notification n) => switch (n.type) {
  NotificationType.NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE => (
    'You helped ${formatFullCount(n.milestone.toInt())} people',
    ' see the full story',
  ),
  NotificationType.NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST => (
    'Readers added context',
    ' to your post',
  ),
  NotificationType.NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED => (
    'Your context is live',
    '. People found it helpful, so it shows under the post',
  ),
  NotificationType.NOTIFICATION_TYPE_STORY_NOTE_DECLINED => (
    "Your context isn't shown",
    ". People didn't find it helpful enough this time",
  ),
  _ => null,
};

/// Lines of the sentence a row shows before it ends in an ellipsis; larger
/// text gets as many more as it needs for the same words.
const kNotificationTextLines = 3;

/// A run of a row's sentence: its words, and whether they are set in bold (who
/// did it, and which plan it is about).
typedef _Words = (String, {bool bold});

/// One notification, the same at every width: the person's photo with a small
/// mark for what they did (a change to a plan leads with the plan), the
/// sentence, the time, a line of what it is about ([detail]) and the control
/// that answers it ([action]).
///
/// The row is one button and says its sentence, detail, names, time and
/// "unread" as one label; [action] stays a control of its own.
class NotificationRow extends StatelessWidget {
  const NotificationRow({
    super.key,
    required this.notification,
    required this.unread,
    required this.now,
    required this.onTap,
    this.action,
    this.subject,
    this.detail,
  });

  final pb.Notification notification;
  final bool unread;
  final DateTime now;
  final VoidCallback onTap;

  /// The post or plan the row is about, once it is read.
  final NotificationSubject? subject;

  /// Said under the sentence in place of the [subject]'s own words (the note
  /// that came with a request).
  final String? detail;

  /// A control on its own line under the sentence; nothing when null.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = notification;
    final type = n.type;
    final actor = applyUserSummaryOverlay(
      n.actor,
      watchUserSummary(context, n.actor.userId),
    );
    String nameOf(common.AuthorSnapshot a) =>
        a.displayName.isEmpty ? '@${a.handle}' : a.displayName;
    final name = nameOf(actor);
    final plan = subject?.plan;
    final title = plan?.beacon.title ?? '';
    // A plan that changed is the subject itself; the person is not named.
    final planLeads =
        title.isNotEmpty &&
        (type == NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED ||
            type == NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED);
    final move =
        planLeads &&
            type == NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED &&
            n.hasPreviousStartAt() &&
            n.hasStartAt()
        ? planMoveText(
            n.previousStartAt.toDateTime().toLocal(),
            n.startAt.toDateTime().toLocal(),
            now: now.toLocal(),
          )
        : null;
    final others = n.actorCount - 1;
    final happened = _happened(n);
    final after = <_Words>[
      if (happened != null)
        (happened.$2, bold: false)
      else if (planLeads && move != null) ...[
        (' moved to ', bold: false),
        (move.to, bold: true),
        if (move.day.isNotEmpty) (move.day, bold: false),
      ] else if (planLeads)
        type == NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED
            ? (' has changed', bold: false)
            : (' was cancelled', bold: false)
      else ...[
        if (others > 0)
          (others == 1 ? ' and 1 other' : ' and $others others', bold: false),
        if (title.isNotEmpty &&
            type == NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST) ...[
          (' asked to join ', bold: false),
          (title, bold: true),
        ] else if (title.isNotEmpty &&
            type == NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED) ...[
          (' accepted you into ', bold: false),
          (title, bold: true),
        ] else
          (' ${_verb(type, many: others > 0)}', bold: false),
      ],
    ];
    final detail =
        this.detail ??
        (move == null
            ? _detailOf(plan)
            : 'It was ${move.from}. ${_sentenceCase(planLineNote(plan!))}.') ??
        subject?.text ??
        '';
    // The tick of the person named, said after the name.
    final verified = planLeads || happened != null
        ? null
        : verifiedKindOf(
            brand: actor.verified,
            subscriber: actor.subscriptionVerified,
          );
    final created = n.hasCreatedAt() ? n.createdAt.toDateTime() : null;
    final lead = happened != null
        ? happened.$1
        : planLeads
        ? title
        : name;
    final label = [
      '${verified == null ? lead : '$lead, ${verified.label},'}'
          '${after.map((w) => w.$1).join()}',
      if (detail.isNotEmpty) detail,
      if (n.actorCount > 1 && n.actors.length > 1)
        n.actors.map(nameOf).join(', '),
      if (created != null) formatRelativeTimeSpoken(created, now),
      if (unread) 'unread',
    ].join(', ');

    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: unread
            ? (theme.brightness == Brightness.light
                  ? AppPalette.notificationUnreadLight
                  : theme.colorScheme.primary.withValues(
                      alpha: AppOpacity.rowTint,
                    ))
            : Colors.transparent,
        child: AppInkWell(
          onTap: onTap,
          // The row above speaks for it.
          excludeFromSemantics: true,
          child: AppTapAreaHost(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.smd,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  ExcludeSemantics(
                    child: _Lead(
                      type: type,
                      actors: [
                        if (n.actorCount > 1 && n.actors.length > 1)
                          for (final a in n.actors.take(2))
                            applyUserSummaryOverlay(
                              a,
                              watchUserSummary(context, a.userId),
                            )
                        else
                          actor,
                      ],
                      plan: planLeads ? plan : null,
                      nobody: happened != null,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _sentence(
                                  theme,
                                  lead,
                                  verified,
                                  after,
                                  lines:
                                      (kNotificationTextLines *
                                              MediaQuery.textScalerOf(context)
                                                  .scale(1))
                                          .ceil(),
                                ),
                              ),
                              if (created != null) ...[
                                const SizedBox(width: 10),
                                _time(theme, notificationTime(created, now)),
                              ],
                              if (unread)
                                const Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    start: 6,
                                    top: AppSpacing.xs,
                                  ),
                                  child: AppUnreadDot(
                                    key: ValueKey('notification-unread-dot'),
                                    semanticsLabel: 'Unread',
                                    ringColor: Colors.transparent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (detail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          ExcludeSemantics(
                            child: Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.dzSubtitle(theme)
                                  .copyWith(height: 20 / 14),
                            ),
                          ),
                        ],
                        if (action case final action?) ...[
                          const SizedBox(height: AppSpacing.sm),
                          action,
                        ],
                      ],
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

  static String _sentenceCase(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  /// When a plan is now, with the viewer's part in it.
  String? _detailOf(beacons.BeaconView? plan) {
    if (plan == null) return null;
    final when = planWhenText(
      plan.beacon.startAt.toDateTime().toLocal(),
      now: now,
    );
    return switch (notification.type) {
      NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST => null,
      NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED => when,
      _ => '$when, ${planLineNote(plan)}',
    };
  }

  Widget _sentence(
    ThemeData theme,
    String lead,
    VerifiedKind? verified,
    List<_Words> after, {
    required int lines,
  }) {
    final style = AppTextStyles.dzBodyReply(theme);
    final bold = style.copyWith(fontWeight: AppTypeTokens.weightUi);
    return Text.rich(
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      TextSpan(
        style: style,
        children: [
          TextSpan(text: lead, style: bold),
          if (verified != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
                child: VerifiedBadge(
                  kind: verified,
                  nameStyle: bold,
                  inTextSpan: true,
                ),
              ),
            ),
          for (final words in after)
            TextSpan(text: words.$1, style: words.bold ? bold : null),
        ],
      ),
    );
  }

  Widget _time(ThemeData theme, String time) => Text(
    time,
    maxLines: 1,
    style: AppTextStyles.dzMeta(theme).copyWith(height: 21 / 13),
  );
}

/// Who or what a row starts with, 44 dp: one photo, two overlapping ones, or
/// the drawing of a [plan]; the mark of what happened sits on its corner.
class _Lead extends StatelessWidget {
  const _Lead({
    required this.type,
    required this.actors,
    this.plan,
    this.nobody = false,
  });

  final NotificationType type;
  final List<common.AuthorSnapshot> actors;
  final beacons.BeaconView? plan;

  /// Nobody did it alone ([_happened]): the Full Story book, with no mark.
  final bool nobody;

  static const _size = 44.0;

  Widget _photo(common.AuthorSnapshot actor, double size, {double ring = 0}) =>
      AppAvatar(
        url: actor.avatarUrl,
        radius: size / 2,
        ring: ring,
        name: actor.displayName.isEmpty ? actor.handle : actor.displayName,
      );

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _size,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        if (plan case final plan?)
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            child: AppScene(activityScene(plan.beacon.activity)),
          )
        else if (actors.length > 1) ...[
          _photo(actors[0], 32),
          PositionedDirectional(
            start: 14,
            top: 14,
            child: _photo(actors[1], 30, ring: 2),
          ),
        ] else if (nobody)
          AppIconDisc(
            icon: DzIcons.book,
            size: _size,
            fill: context.appColors.tealTint,
            ink: context.appColors.accentText,
          )
        else
          _photo(actors.first, _size),
        if (!nobody)
          PositionedDirectional(
            end: -4 - _Mark.ring,
            bottom: -4 - _Mark.ring,
            child: _Mark(type: type),
          ),
      ],
    ),
  );
}

/// The small round mark of what a notification is.
class _Mark extends StatelessWidget {
  const _Mark({required this.type});

  final NotificationType type;

  static const _size = 24.0;
  static const ring = 2.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, tone) = switch (type) {
      NotificationType.NOTIFICATION_TYPE_LIKE => (
        DzIcons.like,
        AppNotificationMark.like,
      ),
      NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST ||
      NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED => (
        DzIcons.plans,
        AppNotificationMark.plan,
      ),
      NotificationType.NOTIFICATION_TYPE_BEACON_UPDATED ||
      NotificationType.NOTIFICATION_TYPE_BEACON_CANCELLED => (
        DzIcons.calendar,
        AppNotificationMark.change,
      ),
      NotificationType.NOTIFICATION_TYPE_FOLLOW ||
      NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST ||
      NotificationType.NOTIFICATION_TYPE_FOLLOW_ACCEPTED => (
        DzIcons.personAdd,
        AppNotificationMark.people,
      ),
      _ when isCommunityType(type) => (
        DzIcons.shield,
        AppNotificationMark.people,
      ),
      NotificationType.NOTIFICATION_TYPE_REPOST => (
        DzIcons.repost,
        AppNotificationMark.plan,
      ),
      NotificationType.NOTIFICATION_TYPE_MENTION => (
        DzIcons.at,
        AppNotificationMark.words,
      ),
      NotificationType.NOTIFICATION_TYPE_REPLY ||
      NotificationType.NOTIFICATION_TYPE_QUOTE => (
        DzIcons.reply,
        AppNotificationMark.words,
      ),
      _ => (DzIcons.bell, AppNotificationMark.words),
    };
    final (fill, ink) = theme.brightness == Brightness.light
        ? tone.light
        : tone.dark;
    return Container(
      width: _size + 2 * ring,
      height: _size + 2 * ring,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: theme.scaffoldBackgroundColor, width: ring),
      ),
      alignment: Alignment.center,
      child: DzIcon(
        icon,
        size: 14,
        color: ink,
        strokeWidth: 2.4,
        fill: icon == DzIcons.like ? 1 : 0,
        fillColor: ink,
      ),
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
  NotificationType.NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE =>
    kNotificationTypeStoryImpact,
  NotificationType.NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST =>
    kNotificationTypeStoryContext,
  NotificationType.NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED =>
    kNotificationTypeStoryNotePublished,
  NotificationType.NOTIFICATION_TYPE_STORY_NOTE_DECLINED =>
    kNotificationTypeStoryNoteDeclined,
  _ => '',
};
