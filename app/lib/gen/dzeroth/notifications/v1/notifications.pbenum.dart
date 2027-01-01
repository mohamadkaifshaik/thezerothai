// This is a generated file - do not edit.
//
// Generated from dzeroth/notifications/v1/notifications.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class NotificationType extends $pb.ProtobufEnum {
  static const NotificationType NOTIFICATION_TYPE_UNSPECIFIED =
      NotificationType._(
          0, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_UNSPECIFIED');

  /// actor started following you.
  static const NotificationType NOTIFICATION_TYPE_FOLLOW =
      NotificationType._(1, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_FOLLOW');

  /// actor mentioned you in post_id.
  static const NotificationType NOTIFICATION_TYPE_MENTION =
      NotificationType._(2, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_MENTION');

  /// actor replied to your post; post_id is the reply.
  static const NotificationType NOTIFICATION_TYPE_REPLY =
      NotificationType._(3, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_REPLY');

  /// actor(s) liked your post_id. Collapsed per post per hour: one row, actor_count grows (the row remembers the
  /// last 50 distinct actors; actor_count keeps counting beyond that).
  static const NotificationType NOTIFICATION_TYPE_LIKE =
      NotificationType._(4, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_LIKE');

  /// actor reposted your post_id.
  static const NotificationType NOTIFICATION_TYPE_REPOST =
      NotificationType._(5, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_REPOST');

  /// actor quoted your post; post_id is the quote post.
  static const NotificationType NOTIFICATION_TYPE_QUOTE =
      NotificationType._(6, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_QUOTE');

  /// actor asked to follow you, a protected account. post_id is empty; tapping opens the follow requests
  /// screen. One row per requester for 90 days: a withdrawn or declined request keeps its row, and asking again adds
  /// no row and no push. The requests screen (ListFollowRequests) is the truth.
  static const NotificationType NOTIFICATION_TYPE_FOLLOW_REQUEST =
      NotificationType._(
          7, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_FOLLOW_REQUEST');

  /// actor accepted your follow request. post_id is empty; tapping opens the actor's profile. A decline
  /// sends nothing.
  static const NotificationType NOTIFICATION_TYPE_FOLLOW_ACCEPTED =
      NotificationType._(
          8, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_FOLLOW_ACCEPTED');

  /// PUSH DATA ONLY: a direct message arrived. It writes no row in users/{uid}/notifications, does not
  /// move unread_notification_count, and is NEVER returned by ListNotifications. It appears only as the FCM data field
  /// type = "message", next to conversationId (no sender, no text, no uid); the push text is generic ("New message").
  /// Sent only when the recipient has both notifications and messaging on, the conversation is accepted on their side
  /// and they did not mute the sender. Tapping opens the conversation (MessagingService.ListMessages).
  static const NotificationType NOTIFICATION_TYPE_MESSAGE =
      NotificationType._(9, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_MESSAGE');

  /// actor asked to join your beacon (beacon_id). post_id is empty.
  static const NotificationType NOTIFICATION_TYPE_BEACON_REQUEST =
      NotificationType._(
          10, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_BEACON_REQUEST');

  /// actor (the organiser) accepted your request to join their beacon (beacon_id). post_id is empty.
  static const NotificationType NOTIFICATION_TYPE_BEACON_ACCEPTED =
      NotificationType._(
          11, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_BEACON_ACCEPTED');

  /// actor (the organiser) cancelled a beacon you were accepted to (beacon_id). post_id is empty.
  static const NotificationType NOTIFICATION_TYPE_BEACON_CANCELLED =
      NotificationType._(
          12, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_BEACON_CANCELLED');

  /// actor (the organiser) changed the start time, duration or cost of a beacon you were accepted to (beacon_id).
  /// post_id is empty. One row per edit; you stay accepted and may leave. Tapping opens the beacon.
  static const NotificationType NOTIFICATION_TYPE_BEACON_UPDATED =
      NotificationType._(
          13, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_BEACON_UPDATED');

  /// actor (the owner or a moderator) banned you from a community (community_id). post_id is empty. One row per ban.
  /// Tapping opens the community.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_BANNED =
      NotificationType._(
          14, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_BANNED');

  /// actor (the owner or a moderator) lifted your ban in a community (community_id); you may join again. One row per unban.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_UNBANNED =
      NotificationType._(
          15, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_UNBANNED');

  /// actor (the owner) made you a moderator of a community (community_id). One row per appointment.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED =
      NotificationType._(16,
          _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED');

  /// actor (the owner) removed you as a moderator of a community (community_id); you stay a member. One row per removal.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED =
      NotificationType._(
          17,
          _omitEnumNames
              ? ''
              : 'NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED');

  /// actor (the owner or a moderator) removed you from a community (community_id) without a ban; you may join again.
  /// One row per removal.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_REMOVED =
      NotificationType._(
          18, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_REMOVED');

  /// actor (the former owner) made you the owner of a community (community_id). One row per transfer.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_OWNER =
      NotificationType._(
          19, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_OWNER');

  /// actor asked to join a PRIVATE community you own or moderate (community_id). One row per community per hour, so a
  /// burst of requests is one row; actor is the first requester of that hour. Tapping opens the community's Requests page.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST =
      NotificationType._(
          20, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST');

  /// actor (the owner or a moderator) approved your request to join a PRIVATE community (community_id). One row per approval.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED =
      NotificationType._(21,
          _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED');

  /// actor (the owner or a moderator) approved your post waiting in a community (community_id, post_id). One row per post.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED =
      NotificationType._(22,
          _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED');

  /// actor (the owner or a moderator) declined your post waiting in a community (community_id, post_id). One row per post.
  static const NotificationType NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED =
      NotificationType._(23,
          _omitEnumNames ? '' : 'NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED');

  /// The caller's Full Story notes reached a fixed milestone of people helped (milestone: 10, 50, 250, 1,000 or 10,000).
  /// Nobody did it: actor is unset and actor_count is 0; post_id is empty. One row per milestone, ever. Tapping opens the
  /// caller's own profile.
  static const NotificationType NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE =
      NotificationType._(
          24, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE');

  /// Readers' context is now shown under your post (post_id). Nobody did it alone: actor is unset and actor_count is 0. One
  /// row per post, ever. Tapping opens the post.
  static const NotificationType NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST =
      NotificationType._(
          25, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST');

  /// People found your Full Story note helpful: it is now shown under the post (post_id). actor is unset, as above. One row
  /// per note, ever. Tapping opens the post.
  static const NotificationType NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED =
      NotificationType._(
          26, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED');

  /// People did not find your Full Story note helpful, so it is not shown (post_id). actor is unset, as above. One row per
  /// note, ever. Tapping opens the post.
  static const NotificationType NOTIFICATION_TYPE_STORY_NOTE_DECLINED =
      NotificationType._(
          27, _omitEnumNames ? '' : 'NOTIFICATION_TYPE_STORY_NOTE_DECLINED');

  static const $core.List<NotificationType> values = <NotificationType>[
    NOTIFICATION_TYPE_UNSPECIFIED,
    NOTIFICATION_TYPE_FOLLOW,
    NOTIFICATION_TYPE_MENTION,
    NOTIFICATION_TYPE_REPLY,
    NOTIFICATION_TYPE_LIKE,
    NOTIFICATION_TYPE_REPOST,
    NOTIFICATION_TYPE_QUOTE,
    NOTIFICATION_TYPE_FOLLOW_REQUEST,
    NOTIFICATION_TYPE_FOLLOW_ACCEPTED,
    NOTIFICATION_TYPE_MESSAGE,
    NOTIFICATION_TYPE_BEACON_REQUEST,
    NOTIFICATION_TYPE_BEACON_ACCEPTED,
    NOTIFICATION_TYPE_BEACON_CANCELLED,
    NOTIFICATION_TYPE_BEACON_UPDATED,
    NOTIFICATION_TYPE_COMMUNITY_BANNED,
    NOTIFICATION_TYPE_COMMUNITY_UNBANNED,
    NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED,
    NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED,
    NOTIFICATION_TYPE_COMMUNITY_REMOVED,
    NOTIFICATION_TYPE_COMMUNITY_OWNER,
    NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST,
    NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED,
    NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED,
    NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED,
    NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE,
    NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST,
    NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED,
    NOTIFICATION_TYPE_STORY_NOTE_DECLINED,
  ];

  static final $core.List<NotificationType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 27);
  static NotificationType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const NotificationType._(super.value, super.name);
}

class DevicePlatform extends $pb.ProtobufEnum {
  static const DevicePlatform DEVICE_PLATFORM_UNSPECIFIED =
      DevicePlatform._(0, _omitEnumNames ? '' : 'DEVICE_PLATFORM_UNSPECIFIED');
  static const DevicePlatform DEVICE_PLATFORM_IOS =
      DevicePlatform._(1, _omitEnumNames ? '' : 'DEVICE_PLATFORM_IOS');
  static const DevicePlatform DEVICE_PLATFORM_ANDROID =
      DevicePlatform._(2, _omitEnumNames ? '' : 'DEVICE_PLATFORM_ANDROID');
  static const DevicePlatform DEVICE_PLATFORM_WEB =
      DevicePlatform._(3, _omitEnumNames ? '' : 'DEVICE_PLATFORM_WEB');

  static const $core.List<DevicePlatform> values = <DevicePlatform>[
    DEVICE_PLATFORM_UNSPECIFIED,
    DEVICE_PLATFORM_IOS,
    DEVICE_PLATFORM_ANDROID,
    DEVICE_PLATFORM_WEB,
  ];

  static final $core.List<DevicePlatform?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static DevicePlatform? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DevicePlatform._(super.value, super.name);
}

/// Opt-in digest cadence for calm summaries (dispatched by the existing daily-maintenance job).
class DigestMode extends $pb.ProtobufEnum {
  static const DigestMode DIGEST_MODE_UNSPECIFIED =
      DigestMode._(0, _omitEnumNames ? '' : 'DIGEST_MODE_UNSPECIFIED');
  static const DigestMode DIGEST_MODE_OFF =
      DigestMode._(1, _omitEnumNames ? '' : 'DIGEST_MODE_OFF');
  static const DigestMode DIGEST_MODE_DAILY =
      DigestMode._(2, _omitEnumNames ? '' : 'DIGEST_MODE_DAILY');
  static const DigestMode DIGEST_MODE_WEEKLY =
      DigestMode._(3, _omitEnumNames ? '' : 'DIGEST_MODE_WEEKLY');

  static const $core.List<DigestMode> values = <DigestMode>[
    DIGEST_MODE_UNSPECIFIED,
    DIGEST_MODE_OFF,
    DIGEST_MODE_DAILY,
    DIGEST_MODE_WEEKLY,
  ];

  static final $core.List<DigestMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static DigestMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DigestMode._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
