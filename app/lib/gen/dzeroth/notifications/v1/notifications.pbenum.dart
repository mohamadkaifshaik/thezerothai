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
  ];

  static final $core.List<NotificationType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 13);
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

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
