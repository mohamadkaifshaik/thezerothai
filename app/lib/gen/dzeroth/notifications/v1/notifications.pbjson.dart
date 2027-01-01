// This is a generated file - do not edit.
//
// Generated from dzeroth/notifications/v1/notifications.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pbjson.dart'
    as $1;

import '../../common/v1/common.pbjson.dart' as $0;

@$core.Deprecated('Use notificationTypeDescriptor instead')
const NotificationType$json = {
  '1': 'NotificationType',
  '2': [
    {'1': 'NOTIFICATION_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'NOTIFICATION_TYPE_FOLLOW', '2': 1},
    {'1': 'NOTIFICATION_TYPE_MENTION', '2': 2},
    {'1': 'NOTIFICATION_TYPE_REPLY', '2': 3},
    {'1': 'NOTIFICATION_TYPE_LIKE', '2': 4},
    {'1': 'NOTIFICATION_TYPE_REPOST', '2': 5},
    {'1': 'NOTIFICATION_TYPE_QUOTE', '2': 6},
    {'1': 'NOTIFICATION_TYPE_FOLLOW_REQUEST', '2': 7},
    {'1': 'NOTIFICATION_TYPE_FOLLOW_ACCEPTED', '2': 8},
    {'1': 'NOTIFICATION_TYPE_MESSAGE', '2': 9},
    {'1': 'NOTIFICATION_TYPE_BEACON_REQUEST', '2': 10},
    {'1': 'NOTIFICATION_TYPE_BEACON_ACCEPTED', '2': 11},
    {'1': 'NOTIFICATION_TYPE_BEACON_CANCELLED', '2': 12},
    {'1': 'NOTIFICATION_TYPE_BEACON_UPDATED', '2': 13},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_BANNED', '2': 14},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_UNBANNED', '2': 15},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_MODERATOR_ADDED', '2': 16},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_MODERATOR_REMOVED', '2': 17},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_REMOVED', '2': 18},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_OWNER', '2': 19},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_JOIN_REQUEST', '2': 20},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_JOIN_APPROVED', '2': 21},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_POST_APPROVED', '2': 22},
    {'1': 'NOTIFICATION_TYPE_COMMUNITY_POST_DECLINED', '2': 23},
    {'1': 'NOTIFICATION_TYPE_STORY_IMPACT_MILESTONE', '2': 24},
    {'1': 'NOTIFICATION_TYPE_STORY_CONTEXT_ON_POST', '2': 25},
    {'1': 'NOTIFICATION_TYPE_STORY_NOTE_PUBLISHED', '2': 26},
    {'1': 'NOTIFICATION_TYPE_STORY_NOTE_DECLINED', '2': 27},
  ],
};

/// Descriptor for `NotificationType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List notificationTypeDescriptor = $convert.base64Decode(
    'ChBOb3RpZmljYXRpb25UeXBlEiEKHU5PVElGSUNBVElPTl9UWVBFX1VOU1BFQ0lGSUVEEAASHA'
    'oYTk9USUZJQ0FUSU9OX1RZUEVfRk9MTE9XEAESHQoZTk9USUZJQ0FUSU9OX1RZUEVfTUVOVElP'
    'ThACEhsKF05PVElGSUNBVElPTl9UWVBFX1JFUExZEAMSGgoWTk9USUZJQ0FUSU9OX1RZUEVfTE'
    'lLRRAEEhwKGE5PVElGSUNBVElPTl9UWVBFX1JFUE9TVBAFEhsKF05PVElGSUNBVElPTl9UWVBF'
    'X1FVT1RFEAYSJAogTk9USUZJQ0FUSU9OX1RZUEVfRk9MTE9XX1JFUVVFU1QQBxIlCiFOT1RJRk'
    'lDQVRJT05fVFlQRV9GT0xMT1dfQUNDRVBURUQQCBIdChlOT1RJRklDQVRJT05fVFlQRV9NRVNT'
    'QUdFEAkSJAogTk9USUZJQ0FUSU9OX1RZUEVfQkVBQ09OX1JFUVVFU1QQChIlCiFOT1RJRklDQV'
    'RJT05fVFlQRV9CRUFDT05fQUNDRVBURUQQCxImCiJOT1RJRklDQVRJT05fVFlQRV9CRUFDT05f'
    'Q0FOQ0VMTEVEEAwSJAogTk9USUZJQ0FUSU9OX1RZUEVfQkVBQ09OX1VQREFURUQQDRImCiJOT1'
    'RJRklDQVRJT05fVFlQRV9DT01NVU5JVFlfQkFOTkVEEA4SKAokTk9USUZJQ0FUSU9OX1RZUEVf'
    'Q09NTVVOSVRZX1VOQkFOTkVEEA8SLworTk9USUZJQ0FUSU9OX1RZUEVfQ09NTVVOSVRZX01PRE'
    'VSQVRPUl9BRERFRBAQEjEKLU5PVElGSUNBVElPTl9UWVBFX0NPTU1VTklUWV9NT0RFUkFUT1Jf'
    'UkVNT1ZFRBAREicKI05PVElGSUNBVElPTl9UWVBFX0NPTU1VTklUWV9SRU1PVkVEEBISJQohTk'
    '9USUZJQ0FUSU9OX1RZUEVfQ09NTVVOSVRZX09XTkVSEBMSLAooTk9USUZJQ0FUSU9OX1RZUEVf'
    'Q09NTVVOSVRZX0pPSU5fUkVRVUVTVBAUEi0KKU5PVElGSUNBVElPTl9UWVBFX0NPTU1VTklUWV'
    '9KT0lOX0FQUFJPVkVEEBUSLQopTk9USUZJQ0FUSU9OX1RZUEVfQ09NTVVOSVRZX1BPU1RfQVBQ'
    'Uk9WRUQQFhItCilOT1RJRklDQVRJT05fVFlQRV9DT01NVU5JVFlfUE9TVF9ERUNMSU5FRBAXEi'
    'wKKE5PVElGSUNBVElPTl9UWVBFX1NUT1JZX0lNUEFDVF9NSUxFU1RPTkUQGBIrCidOT1RJRklD'
    'QVRJT05fVFlQRV9TVE9SWV9DT05URVhUX09OX1BPU1QQGRIqCiZOT1RJRklDQVRJT05fVFlQRV'
    '9TVE9SWV9OT1RFX1BVQkxJU0hFRBAaEikKJU5PVElGSUNBVElPTl9UWVBFX1NUT1JZX05PVEVf'
    'REVDTElORUQQGw==');

@$core.Deprecated('Use devicePlatformDescriptor instead')
const DevicePlatform$json = {
  '1': 'DevicePlatform',
  '2': [
    {'1': 'DEVICE_PLATFORM_UNSPECIFIED', '2': 0},
    {'1': 'DEVICE_PLATFORM_IOS', '2': 1},
    {'1': 'DEVICE_PLATFORM_ANDROID', '2': 2},
    {'1': 'DEVICE_PLATFORM_WEB', '2': 3},
  ],
};

/// Descriptor for `DevicePlatform`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List devicePlatformDescriptor = $convert.base64Decode(
    'Cg5EZXZpY2VQbGF0Zm9ybRIfChtERVZJQ0VfUExBVEZPUk1fVU5TUEVDSUZJRUQQABIXChNERV'
    'ZJQ0VfUExBVEZPUk1fSU9TEAESGwoXREVWSUNFX1BMQVRGT1JNX0FORFJPSUQQAhIXChNERVZJ'
    'Q0VfUExBVEZPUk1fV0VCEAM=');

@$core.Deprecated('Use digestModeDescriptor instead')
const DigestMode$json = {
  '1': 'DigestMode',
  '2': [
    {'1': 'DIGEST_MODE_UNSPECIFIED', '2': 0},
    {'1': 'DIGEST_MODE_OFF', '2': 1},
    {'1': 'DIGEST_MODE_DAILY', '2': 2},
    {'1': 'DIGEST_MODE_WEEKLY', '2': 3},
  ],
};

/// Descriptor for `DigestMode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List digestModeDescriptor = $convert.base64Decode(
    'CgpEaWdlc3RNb2RlEhsKF0RJR0VTVF9NT0RFX1VOU1BFQ0lGSUVEEAASEwoPRElHRVNUX01PRE'
    'VfT0ZGEAESFQoRRElHRVNUX01PREVfREFJTFkQAhIWChJESUdFU1RfTU9ERV9XRUVLTFkQAw==');

@$core.Deprecated('Use notificationDescriptor instead')
const Notification$json = {
  '1': 'Notification',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'id'},
    {
      '1': 'type',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.notifications.v1.NotificationType',
      '10': 'type'
    },
    {
      '1': 'actor',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'actor'
    },
    {'1': 'actor_count', '3': 4, '4': 1, '5': 5, '10': 'actorCount'},
    {'1': 'post_id', '3': 5, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'beacon_id', '3': 7, '4': 1, '5': 9, '10': 'beaconId'},
    {
      '1': 'actors',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'actors'
    },
    {'1': 'community_id', '3': 9, '4': 1, '5': 9, '10': 'communityId'},
    {
      '1': 'previous_start_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'previousStartAt'
    },
    {
      '1': 'start_at',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'startAt'
    },
    {'1': 'milestone', '3': 12, '4': 1, '5': 3, '10': 'milestone'},
  ],
};

/// Descriptor for `Notification`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List notificationDescriptor = $convert.base64Decode(
    'CgxOb3RpZmljYXRpb24SFAoCaWQYASABKAlCBOjgGAJSAmlkEj4KBHR5cGUYAiABKA4yKi5kem'
    'Vyb3RoLm5vdGlmaWNhdGlvbnMudjEuTm90aWZpY2F0aW9uVHlwZVIEdHlwZRI3CgVhY3RvchgD'
    'IAEoCzIhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvclNuYXBzaG90UgVhY3RvchIfCgthY3Rvcl'
    '9jb3VudBgEIAEoBVIKYWN0b3JDb3VudBIXCgdwb3N0X2lkGAUgASgJUgZwb3N0SWQSOQoKY3Jl'
    'YXRlZF9hdBgGIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCWNyZWF0ZWRBdBIbCg'
    'liZWFjb25faWQYByABKAlSCGJlYWNvbklkEjkKBmFjdG9ycxgIIAMoCzIhLmR6ZXJvdGguY29t'
    'bW9uLnYxLkF1dGhvclNuYXBzaG90UgZhY3RvcnMSIQoMY29tbXVuaXR5X2lkGAkgASgJUgtjb2'
    '1tdW5pdHlJZBJGChFwcmV2aW91c19zdGFydF9hdBgKIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5U'
    'aW1lc3RhbXBSD3ByZXZpb3VzU3RhcnRBdBI1CghzdGFydF9hdBgLIAEoCzIaLmdvb2dsZS5wcm'
    '90b2J1Zi5UaW1lc3RhbXBSB3N0YXJ0QXQSHAoJbWlsZXN0b25lGAwgASgDUgltaWxlc3RvbmU=');

@$core.Deprecated('Use listNotificationsRequestDescriptor instead')
const ListNotificationsRequest$json = {
  '1': 'ListNotificationsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'since_token', '3': 3, '4': 1, '5': 9, '10': 'sinceToken'},
  ],
};

/// Descriptor for `ListNotificationsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listNotificationsRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0Tm90aWZpY2F0aW9uc1JlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZR'
    'IdCgpwYWdlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4SHwoLc2luY2VfdG9rZW4YAyABKAlSCnNp'
    'bmNlVG9rZW4=');

@$core.Deprecated('Use listNotificationsResponseDescriptor instead')
const ListNotificationsResponse$json = {
  '1': 'ListNotificationsResponse',
  '2': [
    {
      '1': 'notifications',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.notifications.v1.Notification',
      '10': 'notifications'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'since_token', '3': 3, '4': 1, '5': 9, '10': 'sinceToken'},
    {'1': 'gap_page_token', '3': 4, '4': 1, '5': 9, '10': 'gapPageToken'},
    {
      '1': 'seen_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'seenAt'
    },
  ],
};

/// Descriptor for `ListNotificationsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listNotificationsResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0Tm90aWZpY2F0aW9uc1Jlc3BvbnNlEkwKDW5vdGlmaWNhdGlvbnMYASADKAsyJi5kem'
    'Vyb3RoLm5vdGlmaWNhdGlvbnMudjEuTm90aWZpY2F0aW9uUg1ub3RpZmljYXRpb25zEiYKD25l'
    'eHRfcGFnZV90b2tlbhgCIAEoCVINbmV4dFBhZ2VUb2tlbhIfCgtzaW5jZV90b2tlbhgDIAEoCV'
    'IKc2luY2VUb2tlbhIkCg5nYXBfcGFnZV90b2tlbhgEIAEoCVIMZ2FwUGFnZVRva2VuEjMKB3Nl'
    'ZW5fYXQYBSABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgZzZWVuQXQ=');

@$core.Deprecated('Use markNotificationsSeenRequestDescriptor instead')
const MarkNotificationsSeenRequest$json = {
  '1': 'MarkNotificationsSeenRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `MarkNotificationsSeenRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markNotificationsSeenRequestDescriptor =
    $convert.base64Decode(
        'ChxNYXJrTm90aWZpY2F0aW9uc1NlZW5SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCV'
        'IOaWRlbXBvdGVuY3lLZXk=');

@$core.Deprecated('Use markNotificationsSeenResponseDescriptor instead')
const MarkNotificationsSeenResponse$json = {
  '1': 'MarkNotificationsSeenResponse',
  '2': [
    {
      '1': 'seen_at',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'seenAt'
    },
  ],
};

/// Descriptor for `MarkNotificationsSeenResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markNotificationsSeenResponseDescriptor =
    $convert.base64Decode(
        'Ch1NYXJrTm90aWZpY2F0aW9uc1NlZW5SZXNwb25zZRIzCgdzZWVuX2F0GAEgASgLMhouZ29vZ2'
        'xlLnByb3RvYnVmLlRpbWVzdGFtcFIGc2VlbkF0');

@$core.Deprecated('Use registerDeviceRequestDescriptor instead')
const RegisterDeviceRequest$json = {
  '1': 'RegisterDeviceRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'fcm_token', '3': 3, '4': 1, '5': 9, '10': 'fcmToken'},
    {
      '1': 'platform',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.notifications.v1.DevicePlatform',
      '10': 'platform'
    },
  ],
};

/// Descriptor for `RegisterDeviceRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List registerDeviceRequestDescriptor = $convert.base64Decode(
    'ChVSZWdpc3RlckRldmljZVJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG'
    '90ZW5jeUtleRIbCglkZXZpY2VfaWQYAiABKAlSCGRldmljZUlkEhsKCWZjbV90b2tlbhgDIAEo'
    'CVIIZmNtVG9rZW4SRAoIcGxhdGZvcm0YBCABKA4yKC5kemVyb3RoLm5vdGlmaWNhdGlvbnMudj'
    'EuRGV2aWNlUGxhdGZvcm1SCHBsYXRmb3Jt');

@$core.Deprecated('Use registerDeviceResponseDescriptor instead')
const RegisterDeviceResponse$json = {
  '1': 'RegisterDeviceResponse',
};

/// Descriptor for `RegisterDeviceResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List registerDeviceResponseDescriptor =
    $convert.base64Decode('ChZSZWdpc3RlckRldmljZVJlc3BvbnNl');

@$core.Deprecated('Use unregisterDeviceRequestDescriptor instead')
const UnregisterDeviceRequest$json = {
  '1': 'UnregisterDeviceRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
  ],
};

/// Descriptor for `UnregisterDeviceRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unregisterDeviceRequestDescriptor =
    $convert.base64Decode(
        'ChdVbnJlZ2lzdGVyRGV2aWNlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW'
        '1wb3RlbmN5S2V5EhsKCWRldmljZV9pZBgCIAEoCVIIZGV2aWNlSWQ=');

@$core.Deprecated('Use unregisterDeviceResponseDescriptor instead')
const UnregisterDeviceResponse$json = {
  '1': 'UnregisterDeviceResponse',
};

/// Descriptor for `UnregisterDeviceResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unregisterDeviceResponseDescriptor =
    $convert.base64Decode('ChhVbnJlZ2lzdGVyRGV2aWNlUmVzcG9uc2U=');

@$core.Deprecated('Use notificationPrefsDescriptor instead')
const NotificationPrefs$json = {
  '1': 'NotificationPrefs',
  '2': [
    {'1': 'plans_push', '3': 1, '4': 1, '5': 8, '10': 'plansPush'},
    {
      '1': 'mentions_replies_push',
      '3': 2,
      '4': 1,
      '5': 8,
      '10': 'mentionsRepliesPush'
    },
    {
      '1': 'likes_reposts_push',
      '3': 3,
      '4': 1,
      '5': 8,
      '10': 'likesRepostsPush'
    },
    {'1': 'followers_push', '3': 4, '4': 1, '5': 8, '10': 'followersPush'},
    {'1': 'messages_push', '3': 5, '4': 1, '5': 8, '10': 'messagesPush'},
    {
      '1': 'communities_push',
      '3': 6,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'communitiesPush',
      '17': true
    },
    {
      '1': 'quiet_hours',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.notifications.v1.QuietHours',
      '10': 'quietHours'
    },
    {
      '1': 'paused_until',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'pausedUntil'
    },
    {
      '1': 'digest_mode',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.notifications.v1.DigestMode',
      '10': 'digestMode'
    },
  ],
  '8': [
    {'1': '_communities_push'},
  ],
};

/// Descriptor for `NotificationPrefs`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List notificationPrefsDescriptor = $convert.base64Decode(
    'ChFOb3RpZmljYXRpb25QcmVmcxIdCgpwbGFuc19wdXNoGAEgASgIUglwbGFuc1B1c2gSMgoVbW'
    'VudGlvbnNfcmVwbGllc19wdXNoGAIgASgIUhNtZW50aW9uc1JlcGxpZXNQdXNoEiwKEmxpa2Vz'
    'X3JlcG9zdHNfcHVzaBgDIAEoCFIQbGlrZXNSZXBvc3RzUHVzaBIlCg5mb2xsb3dlcnNfcHVzaB'
    'gEIAEoCFINZm9sbG93ZXJzUHVzaBIjCg1tZXNzYWdlc19wdXNoGAUgASgIUgxtZXNzYWdlc1B1'
    'c2gSLgoQY29tbXVuaXRpZXNfcHVzaBgGIAEoCEgAUg9jb21tdW5pdGllc1B1c2iIAQESRQoLcX'
    'VpZXRfaG91cnMYByABKAsyJC5kemVyb3RoLm5vdGlmaWNhdGlvbnMudjEuUXVpZXRIb3Vyc1IK'
    'cXVpZXRIb3VycxI9CgxwYXVzZWRfdW50aWwYCCABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZX'
    'N0YW1wUgtwYXVzZWRVbnRpbBJFCgtkaWdlc3RfbW9kZRgJIAEoDjIkLmR6ZXJvdGgubm90aWZp'
    'Y2F0aW9ucy52MS5EaWdlc3RNb2RlUgpkaWdlc3RNb2RlQhMKEV9jb21tdW5pdGllc19wdXNo');

@$core.Deprecated('Use quietHoursDescriptor instead')
const QuietHours$json = {
  '1': 'QuietHours',
  '2': [
    {'1': 'enabled', '3': 1, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'start_minute', '3': 2, '4': 1, '5': 5, '10': 'startMinute'},
    {'1': 'end_minute', '3': 3, '4': 1, '5': 5, '10': 'endMinute'},
    {'1': 'time_zone', '3': 4, '4': 1, '5': 9, '10': 'timeZone'},
  ],
};

/// Descriptor for `QuietHours`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List quietHoursDescriptor = $convert.base64Decode(
    'CgpRdWlldEhvdXJzEhgKB2VuYWJsZWQYASABKAhSB2VuYWJsZWQSIQoMc3RhcnRfbWludXRlGA'
    'IgASgFUgtzdGFydE1pbnV0ZRIdCgplbmRfbWludXRlGAMgASgFUgllbmRNaW51dGUSGwoJdGlt'
    'ZV96b25lGAQgASgJUgh0aW1lWm9uZQ==');

@$core.Deprecated('Use getNotificationPrefsRequestDescriptor instead')
const GetNotificationPrefsRequest$json = {
  '1': 'GetNotificationPrefsRequest',
};

/// Descriptor for `GetNotificationPrefsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getNotificationPrefsRequestDescriptor =
    $convert.base64Decode('ChtHZXROb3RpZmljYXRpb25QcmVmc1JlcXVlc3Q=');

@$core.Deprecated('Use getNotificationPrefsResponseDescriptor instead')
const GetNotificationPrefsResponse$json = {
  '1': 'GetNotificationPrefsResponse',
  '2': [
    {
      '1': 'prefs',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.notifications.v1.NotificationPrefs',
      '10': 'prefs'
    },
  ],
};

/// Descriptor for `GetNotificationPrefsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getNotificationPrefsResponseDescriptor =
    $convert.base64Decode(
        'ChxHZXROb3RpZmljYXRpb25QcmVmc1Jlc3BvbnNlEkEKBXByZWZzGAEgASgLMisuZHplcm90aC'
        '5ub3RpZmljYXRpb25zLnYxLk5vdGlmaWNhdGlvblByZWZzUgVwcmVmcw==');

@$core.Deprecated('Use updateNotificationPrefsRequestDescriptor instead')
const UpdateNotificationPrefsRequest$json = {
  '1': 'UpdateNotificationPrefsRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'prefs',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.notifications.v1.NotificationPrefs',
      '10': 'prefs'
    },
  ],
};

/// Descriptor for `UpdateNotificationPrefsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateNotificationPrefsRequestDescriptor =
    $convert.base64Decode(
        'Ch5VcGRhdGVOb3RpZmljYXRpb25QcmVmc1JlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgAS'
        'gJUg5pZGVtcG90ZW5jeUtleRJBCgVwcmVmcxgCIAEoCzIrLmR6ZXJvdGgubm90aWZpY2F0aW9u'
        'cy52MS5Ob3RpZmljYXRpb25QcmVmc1IFcHJlZnM=');

@$core.Deprecated('Use updateNotificationPrefsResponseDescriptor instead')
const UpdateNotificationPrefsResponse$json = {
  '1': 'UpdateNotificationPrefsResponse',
  '2': [
    {
      '1': 'prefs',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.notifications.v1.NotificationPrefs',
      '10': 'prefs'
    },
  ],
};

/// Descriptor for `UpdateNotificationPrefsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateNotificationPrefsResponseDescriptor =
    $convert.base64Decode(
        'Ch9VcGRhdGVOb3RpZmljYXRpb25QcmVmc1Jlc3BvbnNlEkEKBXByZWZzGAEgASgLMisuZHplcm'
        '90aC5ub3RpZmljYXRpb25zLnYxLk5vdGlmaWNhdGlvblByZWZzUgVwcmVmcw==');

const $core.Map<$core.String, $core.dynamic> NotificationServiceBase$json = {
  '1': 'NotificationService',
  '2': [
    {
      '1': 'ListNotifications',
      '2': '.dzeroth.notifications.v1.ListNotificationsRequest',
      '3': '.dzeroth.notifications.v1.ListNotificationsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'MarkNotificationsSeen',
      '2': '.dzeroth.notifications.v1.MarkNotificationsSeenRequest',
      '3': '.dzeroth.notifications.v1.MarkNotificationsSeenResponse'
    },
    {
      '1': 'RegisterDevice',
      '2': '.dzeroth.notifications.v1.RegisterDeviceRequest',
      '3': '.dzeroth.notifications.v1.RegisterDeviceResponse'
    },
    {
      '1': 'UnregisterDevice',
      '2': '.dzeroth.notifications.v1.UnregisterDeviceRequest',
      '3': '.dzeroth.notifications.v1.UnregisterDeviceResponse'
    },
    {
      '1': 'GetNotificationPrefs',
      '2': '.dzeroth.notifications.v1.GetNotificationPrefsRequest',
      '3': '.dzeroth.notifications.v1.GetNotificationPrefsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'UpdateNotificationPrefs',
      '2': '.dzeroth.notifications.v1.UpdateNotificationPrefsRequest',
      '3': '.dzeroth.notifications.v1.UpdateNotificationPrefsResponse'
    },
  ],
};

@$core.Deprecated('Use notificationServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    NotificationServiceBase$messageJson = {
  '.dzeroth.notifications.v1.ListNotificationsRequest':
      ListNotificationsRequest$json,
  '.dzeroth.notifications.v1.ListNotificationsResponse':
      ListNotificationsResponse$json,
  '.dzeroth.notifications.v1.Notification': Notification$json,
  '.dzeroth.common.v1.AuthorSnapshot': $0.AuthorSnapshot$json,
  '.google.protobuf.Timestamp': $1.Timestamp$json,
  '.dzeroth.notifications.v1.MarkNotificationsSeenRequest':
      MarkNotificationsSeenRequest$json,
  '.dzeroth.notifications.v1.MarkNotificationsSeenResponse':
      MarkNotificationsSeenResponse$json,
  '.dzeroth.notifications.v1.RegisterDeviceRequest': RegisterDeviceRequest$json,
  '.dzeroth.notifications.v1.RegisterDeviceResponse':
      RegisterDeviceResponse$json,
  '.dzeroth.notifications.v1.UnregisterDeviceRequest':
      UnregisterDeviceRequest$json,
  '.dzeroth.notifications.v1.UnregisterDeviceResponse':
      UnregisterDeviceResponse$json,
  '.dzeroth.notifications.v1.GetNotificationPrefsRequest':
      GetNotificationPrefsRequest$json,
  '.dzeroth.notifications.v1.GetNotificationPrefsResponse':
      GetNotificationPrefsResponse$json,
  '.dzeroth.notifications.v1.NotificationPrefs': NotificationPrefs$json,
  '.dzeroth.notifications.v1.QuietHours': QuietHours$json,
  '.dzeroth.notifications.v1.UpdateNotificationPrefsRequest':
      UpdateNotificationPrefsRequest$json,
  '.dzeroth.notifications.v1.UpdateNotificationPrefsResponse':
      UpdateNotificationPrefsResponse$json,
};

/// Descriptor for `NotificationService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List notificationServiceDescriptor = $convert.base64Decode(
    'ChNOb3RpZmljYXRpb25TZXJ2aWNlEoEBChFMaXN0Tm90aWZpY2F0aW9ucxIyLmR6ZXJvdGgubm'
    '90aWZpY2F0aW9ucy52MS5MaXN0Tm90aWZpY2F0aW9uc1JlcXVlc3QaMy5kemVyb3RoLm5vdGlm'
    'aWNhdGlvbnMudjEuTGlzdE5vdGlmaWNhdGlvbnNSZXNwb25zZSIDkAIBEogBChVNYXJrTm90aW'
    'ZpY2F0aW9uc1NlZW4SNi5kemVyb3RoLm5vdGlmaWNhdGlvbnMudjEuTWFya05vdGlmaWNhdGlv'
    'bnNTZWVuUmVxdWVzdBo3LmR6ZXJvdGgubm90aWZpY2F0aW9ucy52MS5NYXJrTm90aWZpY2F0aW'
    '9uc1NlZW5SZXNwb25zZRJzCg5SZWdpc3RlckRldmljZRIvLmR6ZXJvdGgubm90aWZpY2F0aW9u'
    'cy52MS5SZWdpc3RlckRldmljZVJlcXVlc3QaMC5kemVyb3RoLm5vdGlmaWNhdGlvbnMudjEuUm'
    'VnaXN0ZXJEZXZpY2VSZXNwb25zZRJ5ChBVbnJlZ2lzdGVyRGV2aWNlEjEuZHplcm90aC5ub3Rp'
    'ZmljYXRpb25zLnYxLlVucmVnaXN0ZXJEZXZpY2VSZXF1ZXN0GjIuZHplcm90aC5ub3RpZmljYX'
    'Rpb25zLnYxLlVucmVnaXN0ZXJEZXZpY2VSZXNwb25zZRKKAQoUR2V0Tm90aWZpY2F0aW9uUHJl'
    'ZnMSNS5kemVyb3RoLm5vdGlmaWNhdGlvbnMudjEuR2V0Tm90aWZpY2F0aW9uUHJlZnNSZXF1ZX'
    'N0GjYuZHplcm90aC5ub3RpZmljYXRpb25zLnYxLkdldE5vdGlmaWNhdGlvblByZWZzUmVzcG9u'
    'c2UiA5ACARKOAQoXVXBkYXRlTm90aWZpY2F0aW9uUHJlZnMSOC5kemVyb3RoLm5vdGlmaWNhdG'
    'lvbnMudjEuVXBkYXRlTm90aWZpY2F0aW9uUHJlZnNSZXF1ZXN0GjkuZHplcm90aC5ub3RpZmlj'
    'YXRpb25zLnYxLlVwZGF0ZU5vdGlmaWNhdGlvblByZWZzUmVzcG9uc2U=');
