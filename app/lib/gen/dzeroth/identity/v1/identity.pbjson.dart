// This is a generated file - do not edit.
//
// Generated from dzeroth/identity/v1/identity.proto.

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
    as $0;

import '../../common/v1/common.pbjson.dart' as $1;

@$core.Deprecated('Use accountStatusDescriptor instead')
const AccountStatus$json = {
  '1': 'AccountStatus',
  '2': [
    {'1': 'ACCOUNT_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'ACCOUNT_STATUS_ACTIVE', '2': 1},
    {'1': 'ACCOUNT_STATUS_SUSPENDED', '2': 2},
    {'1': 'ACCOUNT_STATUS_DELETING', '2': 3},
  ],
};

/// Descriptor for `AccountStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List accountStatusDescriptor = $convert.base64Decode(
    'Cg1BY2NvdW50U3RhdHVzEh4KGkFDQ09VTlRfU1RBVFVTX1VOU1BFQ0lGSUVEEAASGQoVQUNDT1'
    'VOVF9TVEFUVVNfQUNUSVZFEAESHAoYQUNDT1VOVF9TVEFUVVNfU1VTUEVOREVEEAISGwoXQUND'
    'T1VOVF9TVEFUVVNfREVMRVRJTkcQAw==');

@$core.Deprecated('Use socialPlatformDescriptor instead')
const SocialPlatform$json = {
  '1': 'SocialPlatform',
  '2': [
    {'1': 'SOCIAL_PLATFORM_UNSPECIFIED', '2': 0},
    {'1': 'SOCIAL_PLATFORM_X', '2': 1},
    {'1': 'SOCIAL_PLATFORM_INSTAGRAM', '2': 2},
    {'1': 'SOCIAL_PLATFORM_FACEBOOK', '2': 3},
    {'1': 'SOCIAL_PLATFORM_YOUTUBE', '2': 4},
    {'1': 'SOCIAL_PLATFORM_LINKEDIN', '2': 5},
  ],
};

/// Descriptor for `SocialPlatform`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List socialPlatformDescriptor = $convert.base64Decode(
    'Cg5Tb2NpYWxQbGF0Zm9ybRIfChtTT0NJQUxfUExBVEZPUk1fVU5TUEVDSUZJRUQQABIVChFTT0'
    'NJQUxfUExBVEZPUk1fWBABEh0KGVNPQ0lBTF9QTEFURk9STV9JTlNUQUdSQU0QAhIcChhTT0NJ'
    'QUxfUExBVEZPUk1fRkFDRUJPT0sQAxIbChdTT0NJQUxfUExBVEZPUk1fWU9VVFVCRRAEEhwKGF'
    'NPQ0lBTF9QTEFURk9STV9MSU5LRURJThAF');

@$core.Deprecated('Use defaultReplyPolicyDescriptor instead')
const DefaultReplyPolicy$json = {
  '1': 'DefaultReplyPolicy',
  '2': [
    {'1': 'DEFAULT_REPLY_POLICY_UNSPECIFIED', '2': 0},
    {'1': 'DEFAULT_REPLY_POLICY_EVERYONE', '2': 1},
    {'1': 'DEFAULT_REPLY_POLICY_FOLLOWING', '2': 2},
    {'1': 'DEFAULT_REPLY_POLICY_MENTIONED_ONLY', '2': 3},
  ],
};

/// Descriptor for `DefaultReplyPolicy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List defaultReplyPolicyDescriptor = $convert.base64Decode(
    'ChJEZWZhdWx0UmVwbHlQb2xpY3kSJAogREVGQVVMVF9SRVBMWV9QT0xJQ1lfVU5TUEVDSUZJRU'
    'QQABIhCh1ERUZBVUxUX1JFUExZX1BPTElDWV9FVkVSWU9ORRABEiIKHkRFRkFVTFRfUkVQTFlf'
    'UE9MSUNZX0ZPTExPV0lORxACEicKI0RFRkFVTFRfUkVQTFlfUE9MSUNZX01FTlRJT05FRF9PTk'
    'xZEAM=');

@$core.Deprecated('Use dmPolicyDescriptor instead')
const DmPolicy$json = {
  '1': 'DmPolicy',
  '2': [
    {'1': 'DM_POLICY_UNSPECIFIED', '2': 0},
    {'1': 'DM_POLICY_EVERYONE_REQUESTS', '2': 1},
    {'1': 'DM_POLICY_FOLLOWING_ONLY', '2': 2},
  ],
};

/// Descriptor for `DmPolicy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List dmPolicyDescriptor = $convert.base64Decode(
    'CghEbVBvbGljeRIZChVETV9QT0xJQ1lfVU5TUEVDSUZJRUQQABIfChtETV9QT0xJQ1lfRVZFUl'
    'lPTkVfUkVRVUVTVFMQARIcChhETV9QT0xJQ1lfRk9MTE9XSU5HX09OTFkQAg==');

@$core.Deprecated('Use exportStatusDescriptor instead')
const ExportStatus$json = {
  '1': 'ExportStatus',
  '2': [
    {'1': 'EXPORT_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'EXPORT_STATUS_PENDING', '2': 1},
    {'1': 'EXPORT_STATUS_READY', '2': 2},
    {'1': 'EXPORT_STATUS_FAILED', '2': 3},
  ],
};

/// Descriptor for `ExportStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List exportStatusDescriptor = $convert.base64Decode(
    'CgxFeHBvcnRTdGF0dXMSHQoZRVhQT1JUX1NUQVRVU19VTlNQRUNJRklFRBAAEhkKFUVYUE9SVF'
    '9TVEFUVVNfUEVORElORxABEhcKE0VYUE9SVF9TVEFUVVNfUkVBRFkQAhIYChRFWFBPUlRfU1RB'
    'VFVTX0ZBSUxFRBAD');

@$core.Deprecated('Use exportFormatDescriptor instead')
const ExportFormat$json = {
  '1': 'ExportFormat',
  '2': [
    {'1': 'EXPORT_FORMAT_UNSPECIFIED', '2': 0},
    {'1': 'EXPORT_FORMAT_JSON', '2': 1},
    {'1': 'EXPORT_FORMAT_ZIP', '2': 2},
  ],
};

/// Descriptor for `ExportFormat`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List exportFormatDescriptor = $convert.base64Decode(
    'CgxFeHBvcnRGb3JtYXQSHQoZRVhQT1JUX0ZPUk1BVF9VTlNQRUNJRklFRBAAEhYKEkVYUE9SVF'
    '9GT1JNQVRfSlNPThABEhUKEUVYUE9SVF9GT1JNQVRfWklQEAI=');

@$core.Deprecated('Use signInMethodStateDescriptor instead')
const SignInMethodState$json = {
  '1': 'SignInMethodState',
  '2': [
    {'1': 'SIGN_IN_METHOD_STATE_UNSPECIFIED', '2': 0},
    {'1': 'SIGN_IN_METHOD_STATE_CONFIRMED', '2': 1},
    {'1': 'SIGN_IN_METHOD_STATE_UNCONFIRMED', '2': 2},
  ],
};

/// Descriptor for `SignInMethodState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List signInMethodStateDescriptor = $convert.base64Decode(
    'ChFTaWduSW5NZXRob2RTdGF0ZRIkCiBTSUdOX0lOX01FVEhPRF9TVEFURV9VTlNQRUNJRklFRB'
    'AAEiIKHlNJR05fSU5fTUVUSE9EX1NUQVRFX0NPTkZJUk1FRBABEiQKIFNJR05fSU5fTUVUSE9E'
    'X1NUQVRFX1VOQ09ORklSTUVEEAI=');

@$core.Deprecated('Use endSessionsReasonDescriptor instead')
const EndSessionsReason$json = {
  '1': 'EndSessionsReason',
  '2': [
    {'1': 'END_SESSIONS_REASON_UNSPECIFIED', '2': 0},
    {'1': 'END_SESSIONS_REASON_PASSWORD_CHANGED', '2': 1},
    {'1': 'END_SESSIONS_REASON_USER_REQUESTED', '2': 2},
  ],
};

/// Descriptor for `EndSessionsReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List endSessionsReasonDescriptor = $convert.base64Decode(
    'ChFFbmRTZXNzaW9uc1JlYXNvbhIjCh9FTkRfU0VTU0lPTlNfUkVBU09OX1VOU1BFQ0lGSUVEEA'
    'ASKAokRU5EX1NFU1NJT05TX1JFQVNPTl9QQVNTV09SRF9DSEFOR0VEEAESJgoiRU5EX1NFU1NJ'
    'T05TX1JFQVNPTl9VU0VSX1JFUVVFU1RFRBAC');

@$core.Deprecated('Use sessionPlatformDescriptor instead')
const SessionPlatform$json = {
  '1': 'SessionPlatform',
  '2': [
    {'1': 'SESSION_PLATFORM_UNSPECIFIED', '2': 0},
    {'1': 'SESSION_PLATFORM_ANDROID', '2': 1},
    {'1': 'SESSION_PLATFORM_IOS', '2': 2},
    {'1': 'SESSION_PLATFORM_WEB', '2': 3},
  ],
};

/// Descriptor for `SessionPlatform`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List sessionPlatformDescriptor = $convert.base64Decode(
    'Cg9TZXNzaW9uUGxhdGZvcm0SIAocU0VTU0lPTl9QTEFURk9STV9VTlNQRUNJRklFRBAAEhwKGF'
    'NFU1NJT05fUExBVEZPUk1fQU5EUk9JRBABEhgKFFNFU1NJT05fUExBVEZPUk1fSU9TEAISGAoU'
    'U0VTU0lPTl9QTEFURk9STV9XRUIQAw==');

@$core.Deprecated('Use profileDescriptor instead')
const Profile$json = {
  '1': 'Profile',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'handle', '3': 2, '4': 1, '5': 9, '10': 'handle'},
    {'1': 'display_name', '3': 3, '4': 1, '5': 9, '10': 'displayName'},
    {'1': 'bio', '3': 4, '4': 1, '5': 9, '10': 'bio'},
    {'1': 'avatar_url', '3': 5, '4': 1, '5': 9, '10': 'avatarUrl'},
    {'1': 'avatar_thumb_url', '3': 6, '4': 1, '5': 9, '10': 'avatarThumbUrl'},
    {'1': 'is_private', '3': 7, '4': 1, '5': 8, '10': 'isPrivate'},
    {'1': 'verified', '3': 8, '4': 1, '5': 8, '10': 'verified'},
    {'1': 'followers_count', '3': 9, '4': 1, '5': 3, '10': 'followersCount'},
    {'1': 'following_count', '3': 10, '4': 1, '5': 3, '10': 'followingCount'},
    {'1': 'posts_count', '3': 11, '4': 1, '5': 3, '10': 'postsCount'},
    {
      '1': 'created_at',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'location', '3': 15, '4': 1, '5': 9, '10': 'location'},
    {'1': 'website', '3': 16, '4': 1, '5': 9, '10': 'website'},
    {'1': 'pinned_post_id', '3': 17, '4': 1, '5': 9, '10': 'pinnedPostId'},
    {
      '1': 'subscription_verified',
      '3': 18,
      '4': 1,
      '5': 8,
      '10': 'subscriptionVerified'
    },
    {'1': 'read_receipts', '3': 20, '4': 1, '5': 8, '10': 'readReceipts'},
    {
      '1': 'dm_policy',
      '3': 19,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.DmPolicy',
      '10': 'dmPolicy'
    },
    {'1': 'public_id', '3': 21, '4': 1, '5': 9, '8': {}, '10': 'publicId'},
    {'1': 'profile_status', '3': 22, '4': 1, '5': 9, '10': 'profileStatus'},
    {'1': 'limits_replies', '3': 23, '4': 1, '5': 8, '10': 'limitsReplies'},
    {
      '1': 'default_reply_policy',
      '3': 24,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.DefaultReplyPolicy',
      '10': 'defaultReplyPolicy'
    },
    {
      '1': 'verification_tier',
      '3': 25,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.common.v1.VerificationTier',
      '10': 'verificationTier'
    },
    {
      '1': 'social_links',
      '3': 26,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.SocialLink',
      '10': 'socialLinks'
    },
    {'1': 'location_city_id', '3': 27, '4': 1, '5': 9, '10': 'locationCityId'},
    {'1': 'group_adds_off', '3': 28, '4': 1, '5': 8, '10': 'groupAddsOff'},
  ],
  '9': [
    {'1': 13, '2': 14},
    {'1': 14, '2': 15},
  ],
  '10': ['banner_url', 'banner_thumb_url'],
};

/// Descriptor for `Profile`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List profileDescriptor = $convert.base64Decode(
    'CgdQcm9maWxlEh0KB3VzZXJfaWQYASABKAlCBOjgGAFSBnVzZXJJZBIWCgZoYW5kbGUYAiABKA'
    'lSBmhhbmRsZRIhCgxkaXNwbGF5X25hbWUYAyABKAlSC2Rpc3BsYXlOYW1lEhAKA2JpbxgEIAEo'
    'CVIDYmlvEh0KCmF2YXRhcl91cmwYBSABKAlSCWF2YXRhclVybBIoChBhdmF0YXJfdGh1bWJfdX'
    'JsGAYgASgJUg5hdmF0YXJUaHVtYlVybBIdCgppc19wcml2YXRlGAcgASgIUglpc1ByaXZhdGUS'
    'GgoIdmVyaWZpZWQYCCABKAhSCHZlcmlmaWVkEicKD2ZvbGxvd2Vyc19jb3VudBgJIAEoA1IOZm'
    '9sbG93ZXJzQ291bnQSJwoPZm9sbG93aW5nX2NvdW50GAogASgDUg5mb2xsb3dpbmdDb3VudBIf'
    'Cgtwb3N0c19jb3VudBgLIAEoA1IKcG9zdHNDb3VudBI5CgpjcmVhdGVkX2F0GAwgASgLMhouZ2'
    '9vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0EhoKCGxvY2F0aW9uGA8gASgJUghs'
    'b2NhdGlvbhIYCgd3ZWJzaXRlGBAgASgJUgd3ZWJzaXRlEiQKDnBpbm5lZF9wb3N0X2lkGBEgAS'
    'gJUgxwaW5uZWRQb3N0SWQSMwoVc3Vic2NyaXB0aW9uX3ZlcmlmaWVkGBIgASgIUhRzdWJzY3Jp'
    'cHRpb25WZXJpZmllZBIjCg1yZWFkX3JlY2VpcHRzGBQgASgIUgxyZWFkUmVjZWlwdHMSOgoJZG'
    '1fcG9saWN5GBMgASgOMh0uZHplcm90aC5pZGVudGl0eS52MS5EbVBvbGljeVIIZG1Qb2xpY3kS'
    'IQoJcHVibGljX2lkGBUgASgJQgTo4BgDUghwdWJsaWNJZBIlCg5wcm9maWxlX3N0YXR1cxgWIA'
    'EoCVINcHJvZmlsZVN0YXR1cxIlCg5saW1pdHNfcmVwbGllcxgXIAEoCFINbGltaXRzUmVwbGll'
    'cxJZChRkZWZhdWx0X3JlcGx5X3BvbGljeRgYIAEoDjInLmR6ZXJvdGguaWRlbnRpdHkudjEuRG'
    'VmYXVsdFJlcGx5UG9saWN5UhJkZWZhdWx0UmVwbHlQb2xpY3kSUAoRdmVyaWZpY2F0aW9uX3Rp'
    'ZXIYGSABKA4yIy5kemVyb3RoLmNvbW1vbi52MS5WZXJpZmljYXRpb25UaWVyUhB2ZXJpZmljYX'
    'Rpb25UaWVyEkIKDHNvY2lhbF9saW5rcxgaIAMoCzIfLmR6ZXJvdGguaWRlbnRpdHkudjEuU29j'
    'aWFsTGlua1ILc29jaWFsTGlua3MSKAoQbG9jYXRpb25fY2l0eV9pZBgbIAEoCVIObG9jYXRpb2'
    '5DaXR5SWQSJAoOZ3JvdXBfYWRkc19vZmYYHCABKAhSDGdyb3VwQWRkc09mZkoECA0QDkoECA4Q'
    'D1IKYmFubmVyX3VybFIQYmFubmVyX3RodW1iX3VybA==');

@$core.Deprecated('Use socialLinkDescriptor instead')
const SocialLink$json = {
  '1': 'SocialLink',
  '2': [
    {
      '1': 'platform',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.SocialPlatform',
      '10': 'platform'
    },
    {'1': 'url', '3': 2, '4': 1, '5': 9, '10': 'url'},
  ],
};

/// Descriptor for `SocialLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List socialLinkDescriptor = $convert.base64Decode(
    'CgpTb2NpYWxMaW5rEj8KCHBsYXRmb3JtGAEgASgOMiMuZHplcm90aC5pZGVudGl0eS52MS5Tb2'
    'NpYWxQbGF0Zm9ybVIIcGxhdGZvcm0SEAoDdXJsGAIgASgJUgN1cmw=');

@$core.Deprecated('Use createProfileRequestDescriptor instead')
const CreateProfileRequest$json = {
  '1': 'CreateProfileRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'handle', '3': 2, '4': 1, '5': 9, '10': 'handle'},
    {'1': 'display_name', '3': 3, '4': 1, '5': 9, '10': 'displayName'},
  ],
};

/// Descriptor for `CreateProfileRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createProfileRequestDescriptor = $convert.base64Decode(
    'ChRDcmVhdGVQcm9maWxlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EhYKBmhhbmRsZRgCIAEoCVIGaGFuZGxlEiEKDGRpc3BsYXlfbmFtZRgDIAEoCVIL'
    'ZGlzcGxheU5hbWU=');

@$core.Deprecated('Use createProfileResponseDescriptor instead')
const CreateProfileResponse$json = {
  '1': 'CreateProfileResponse',
  '2': [
    {
      '1': 'profile',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.Profile',
      '10': 'profile'
    },
  ],
};

/// Descriptor for `CreateProfileResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createProfileResponseDescriptor = $convert.base64Decode(
    'ChVDcmVhdGVQcm9maWxlUmVzcG9uc2USNgoHcHJvZmlsZRgBIAEoCzIcLmR6ZXJvdGguaWRlbn'
    'RpdHkudjEuUHJvZmlsZVIHcHJvZmlsZQ==');

@$core.Deprecated('Use checkHandleAvailabilityRequestDescriptor instead')
const CheckHandleAvailabilityRequest$json = {
  '1': 'CheckHandleAvailabilityRequest',
  '2': [
    {'1': 'handle', '3': 1, '4': 1, '5': 9, '10': 'handle'},
  ],
};

/// Descriptor for `CheckHandleAvailabilityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkHandleAvailabilityRequestDescriptor =
    $convert.base64Decode(
        'Ch5DaGVja0hhbmRsZUF2YWlsYWJpbGl0eVJlcXVlc3QSFgoGaGFuZGxlGAEgASgJUgZoYW5kbG'
        'U=');

@$core.Deprecated('Use checkHandleAvailabilityResponseDescriptor instead')
const CheckHandleAvailabilityResponse$json = {
  '1': 'CheckHandleAvailabilityResponse',
  '2': [
    {'1': 'available', '3': 1, '4': 1, '5': 8, '10': 'available'},
    {'1': 'reason', '3': 2, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `CheckHandleAvailabilityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkHandleAvailabilityResponseDescriptor =
    $convert.base64Decode(
        'Ch9DaGVja0hhbmRsZUF2YWlsYWJpbGl0eVJlc3BvbnNlEhwKCWF2YWlsYWJsZRgBIAEoCFIJYX'
        'ZhaWxhYmxlEhYKBnJlYXNvbhgCIAEoCVIGcmVhc29u');

@$core.Deprecated('Use suggestHandlesRequestDescriptor instead')
const SuggestHandlesRequest$json = {
  '1': 'SuggestHandlesRequest',
  '2': [
    {'1': 'handle', '3': 1, '4': 1, '5': 9, '10': 'handle'},
  ],
};

/// Descriptor for `SuggestHandlesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List suggestHandlesRequestDescriptor =
    $convert.base64Decode(
        'ChVTdWdnZXN0SGFuZGxlc1JlcXVlc3QSFgoGaGFuZGxlGAEgASgJUgZoYW5kbGU=');

@$core.Deprecated('Use suggestHandlesResponseDescriptor instead')
const SuggestHandlesResponse$json = {
  '1': 'SuggestHandlesResponse',
  '2': [
    {'1': 'handles', '3': 1, '4': 3, '5': 9, '10': 'handles'},
  ],
};

/// Descriptor for `SuggestHandlesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List suggestHandlesResponseDescriptor =
    $convert.base64Decode(
        'ChZTdWdnZXN0SGFuZGxlc1Jlc3BvbnNlEhgKB2hhbmRsZXMYASADKAlSB2hhbmRsZXM=');

@$core.Deprecated('Use getMeRequestDescriptor instead')
const GetMeRequest$json = {
  '1': 'GetMeRequest',
};

/// Descriptor for `GetMeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getMeRequestDescriptor =
    $convert.base64Decode('CgxHZXRNZVJlcXVlc3Q=');

@$core.Deprecated('Use getMeResponseDescriptor instead')
const GetMeResponse$json = {
  '1': 'GetMeResponse',
  '2': [
    {
      '1': 'profile',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.Profile',
      '10': 'profile'
    },
    {
      '1': 'status',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.AccountStatus',
      '10': 'status'
    },
    {'1': 'email_verified', '3': 3, '4': 1, '5': 8, '10': 'emailVerified'},
    {
      '1': 'unread_notification_count',
      '3': 4,
      '4': 1,
      '5': 3,
      '10': 'unreadNotificationCount'
    },
    {'1': 'enabled_features', '3': 5, '4': 3, '5': 9, '10': 'enabledFeatures'},
    {
      '1': 'pending_follow_request_count',
      '3': 6,
      '4': 1,
      '5': 3,
      '10': 'pendingFollowRequestCount'
    },
    {
      '1': 'unread_conversation_count',
      '3': 7,
      '4': 1,
      '5': 3,
      '10': 'unreadConversationCount'
    },
    {
      '1': 'home_tabs',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.common.v1.HomeTab',
      '10': 'homeTabs'
    },
    {
      '1': 'features_needing_update',
      '3': 9,
      '4': 3,
      '5': 9,
      '10': 'featuresNeedingUpdate'
    },
    {
      '1': 'sign_in_methods_need_review',
      '3': 10,
      '4': 1,
      '5': 8,
      '10': 'signInMethodsNeedReview'
    },
  ],
};

/// Descriptor for `GetMeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getMeResponseDescriptor = $convert.base64Decode(
    'Cg1HZXRNZVJlc3BvbnNlEjYKB3Byb2ZpbGUYASABKAsyHC5kemVyb3RoLmlkZW50aXR5LnYxLl'
    'Byb2ZpbGVSB3Byb2ZpbGUSOgoGc3RhdHVzGAIgASgOMiIuZHplcm90aC5pZGVudGl0eS52MS5B'
    'Y2NvdW50U3RhdHVzUgZzdGF0dXMSJQoOZW1haWxfdmVyaWZpZWQYAyABKAhSDWVtYWlsVmVyaW'
    'ZpZWQSOgoZdW5yZWFkX25vdGlmaWNhdGlvbl9jb3VudBgEIAEoA1IXdW5yZWFkTm90aWZpY2F0'
    'aW9uQ291bnQSKQoQZW5hYmxlZF9mZWF0dXJlcxgFIAMoCVIPZW5hYmxlZEZlYXR1cmVzEj8KHH'
    'BlbmRpbmdfZm9sbG93X3JlcXVlc3RfY291bnQYBiABKANSGXBlbmRpbmdGb2xsb3dSZXF1ZXN0'
    'Q291bnQSOgoZdW5yZWFkX2NvbnZlcnNhdGlvbl9jb3VudBgHIAEoA1IXdW5yZWFkQ29udmVyc2'
    'F0aW9uQ291bnQSNwoJaG9tZV90YWJzGAggAygLMhouZHplcm90aC5jb21tb24udjEuSG9tZVRh'
    'YlIIaG9tZVRhYnMSNgoXZmVhdHVyZXNfbmVlZGluZ191cGRhdGUYCSADKAlSFWZlYXR1cmVzTm'
    'VlZGluZ1VwZGF0ZRI8ChtzaWduX2luX21ldGhvZHNfbmVlZF9yZXZpZXcYCiABKAhSF3NpZ25J'
    'bk1ldGhvZHNOZWVkUmV2aWV3');

@$core.Deprecated('Use getProfileRequestDescriptor instead')
const GetProfileRequest$json = {
  '1': 'GetProfileRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '9': 0, '10': 'userId'},
    {'1': 'handle', '3': 2, '4': 1, '5': 9, '9': 0, '10': 'handle'},
    {
      '1': 'public_id',
      '3': 3,
      '4': 1,
      '5': 9,
      '8': {},
      '9': 0,
      '10': 'publicId'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `GetProfileRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getProfileRequestDescriptor = $convert.base64Decode(
    'ChFHZXRQcm9maWxlUmVxdWVzdBIfCgd1c2VyX2lkGAEgASgJQgTo4BgBSABSBnVzZXJJZBIYCg'
    'ZoYW5kbGUYAiABKAlIAFIGaGFuZGxlEiMKCXB1YmxpY19pZBgDIAEoCUIE6OAYA0gAUghwdWJs'
    'aWNJZEIICgZ0YXJnZXQ=');

@$core.Deprecated('Use getProfileResponseDescriptor instead')
const GetProfileResponse$json = {
  '1': 'GetProfileResponse',
  '2': [
    {
      '1': 'profile',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.Profile',
      '10': 'profile'
    },
  ],
};

/// Descriptor for `GetProfileResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getProfileResponseDescriptor = $convert.base64Decode(
    'ChJHZXRQcm9maWxlUmVzcG9uc2USNgoHcHJvZmlsZRgBIAEoCzIcLmR6ZXJvdGguaWRlbnRpdH'
    'kudjEuUHJvZmlsZVIHcHJvZmlsZQ==');

@$core.Deprecated('Use updateProfileRequestDescriptor instead')
const UpdateProfileRequest$json = {
  '1': 'UpdateProfileRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'display_name',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'displayName',
      '17': true
    },
    {'1': 'bio', '3': 3, '4': 1, '5': 9, '9': 1, '10': 'bio', '17': true},
    {
      '1': 'avatar_media_id',
      '3': 4,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'avatarMediaId',
      '17': true
    },
    {
      '1': 'is_private',
      '3': 5,
      '4': 1,
      '5': 8,
      '9': 3,
      '10': 'isPrivate',
      '17': true
    },
    {
      '1': 'location',
      '3': 7,
      '4': 1,
      '5': 9,
      '9': 4,
      '10': 'location',
      '17': true
    },
    {
      '1': 'website',
      '3': 8,
      '4': 1,
      '5': 9,
      '9': 5,
      '10': 'website',
      '17': true
    },
    {
      '1': 'pinned_post_id',
      '3': 9,
      '4': 1,
      '5': 9,
      '9': 6,
      '10': 'pinnedPostId',
      '17': true
    },
    {
      '1': 'read_receipts',
      '3': 11,
      '4': 1,
      '5': 8,
      '9': 7,
      '10': 'readReceipts',
      '17': true
    },
    {
      '1': 'dm_policy',
      '3': 10,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.DmPolicy',
      '9': 8,
      '10': 'dmPolicy',
      '17': true
    },
    {
      '1': 'profile_status',
      '3': 12,
      '4': 1,
      '5': 9,
      '9': 9,
      '10': 'profileStatus',
      '17': true
    },
    {
      '1': 'default_reply_policy',
      '3': 13,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.DefaultReplyPolicy',
      '9': 10,
      '10': 'defaultReplyPolicy',
      '17': true
    },
    {
      '1': 'social_links',
      '3': 14,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.SocialLink',
      '10': 'socialLinks'
    },
    {
      '1': 'update_social_links',
      '3': 15,
      '4': 1,
      '5': 8,
      '9': 11,
      '10': 'updateSocialLinks',
      '17': true
    },
    {
      '1': 'location_city_id',
      '3': 16,
      '4': 1,
      '5': 9,
      '9': 12,
      '10': 'locationCityId',
      '17': true
    },
    {
      '1': 'group_adds_off',
      '3': 17,
      '4': 1,
      '5': 8,
      '9': 13,
      '10': 'groupAddsOff',
      '17': true
    },
  ],
  '8': [
    {'1': '_display_name'},
    {'1': '_bio'},
    {'1': '_avatar_media_id'},
    {'1': '_is_private'},
    {'1': '_location'},
    {'1': '_website'},
    {'1': '_pinned_post_id'},
    {'1': '_read_receipts'},
    {'1': '_dm_policy'},
    {'1': '_profile_status'},
    {'1': '_default_reply_policy'},
    {'1': '_update_social_links'},
    {'1': '_location_city_id'},
    {'1': '_group_adds_off'},
  ],
  '9': [
    {'1': 6, '2': 7},
  ],
  '10': ['banner_media_id'],
};

/// Descriptor for `UpdateProfileRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateProfileRequestDescriptor = $convert.base64Decode(
    'ChRVcGRhdGVQcm9maWxlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EiYKDGRpc3BsYXlfbmFtZRgCIAEoCUgAUgtkaXNwbGF5TmFtZYgBARIVCgNiaW8Y'
    'AyABKAlIAVIDYmlviAEBEisKD2F2YXRhcl9tZWRpYV9pZBgEIAEoCUgCUg1hdmF0YXJNZWRpYU'
    'lkiAEBEiIKCmlzX3ByaXZhdGUYBSABKAhIA1IJaXNQcml2YXRliAEBEh8KCGxvY2F0aW9uGAcg'
    'ASgJSARSCGxvY2F0aW9uiAEBEh0KB3dlYnNpdGUYCCABKAlIBVIHd2Vic2l0ZYgBARIpCg5waW'
    '5uZWRfcG9zdF9pZBgJIAEoCUgGUgxwaW5uZWRQb3N0SWSIAQESKAoNcmVhZF9yZWNlaXB0cxgL'
    'IAEoCEgHUgxyZWFkUmVjZWlwdHOIAQESPwoJZG1fcG9saWN5GAogASgOMh0uZHplcm90aC5pZG'
    'VudGl0eS52MS5EbVBvbGljeUgIUghkbVBvbGljeYgBARIqCg5wcm9maWxlX3N0YXR1cxgMIAEo'
    'CUgJUg1wcm9maWxlU3RhdHVziAEBEl4KFGRlZmF1bHRfcmVwbHlfcG9saWN5GA0gASgOMicuZH'
    'plcm90aC5pZGVudGl0eS52MS5EZWZhdWx0UmVwbHlQb2xpY3lIClISZGVmYXVsdFJlcGx5UG9s'
    'aWN5iAEBEkIKDHNvY2lhbF9saW5rcxgOIAMoCzIfLmR6ZXJvdGguaWRlbnRpdHkudjEuU29jaW'
    'FsTGlua1ILc29jaWFsTGlua3MSMwoTdXBkYXRlX3NvY2lhbF9saW5rcxgPIAEoCEgLUhF1cGRh'
    'dGVTb2NpYWxMaW5rc4gBARItChBsb2NhdGlvbl9jaXR5X2lkGBAgASgJSAxSDmxvY2F0aW9uQ2'
    'l0eUlkiAEBEikKDmdyb3VwX2FkZHNfb2ZmGBEgASgISA1SDGdyb3VwQWRkc09mZogBAUIPCg1f'
    'ZGlzcGxheV9uYW1lQgYKBF9iaW9CEgoQX2F2YXRhcl9tZWRpYV9pZEINCgtfaXNfcHJpdmF0ZU'
    'ILCglfbG9jYXRpb25CCgoIX3dlYnNpdGVCEQoPX3Bpbm5lZF9wb3N0X2lkQhAKDl9yZWFkX3Jl'
    'Y2VpcHRzQgwKCl9kbV9wb2xpY3lCEQoPX3Byb2ZpbGVfc3RhdHVzQhcKFV9kZWZhdWx0X3JlcG'
    'x5X3BvbGljeUIWChRfdXBkYXRlX3NvY2lhbF9saW5rc0ITChFfbG9jYXRpb25fY2l0eV9pZEIR'
    'Cg9fZ3JvdXBfYWRkc19vZmZKBAgGEAdSD2Jhbm5lcl9tZWRpYV9pZA==');

@$core.Deprecated('Use updateProfileResponseDescriptor instead')
const UpdateProfileResponse$json = {
  '1': 'UpdateProfileResponse',
  '2': [
    {
      '1': 'profile',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.Profile',
      '10': 'profile'
    },
  ],
};

/// Descriptor for `UpdateProfileResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateProfileResponseDescriptor = $convert.base64Decode(
    'ChVVcGRhdGVQcm9maWxlUmVzcG9uc2USNgoHcHJvZmlsZRgBIAEoCzIcLmR6ZXJvdGguaWRlbn'
    'RpdHkudjEuUHJvZmlsZVIHcHJvZmlsZQ==');

@$core.Deprecated('Use changeHandleRequestDescriptor instead')
const ChangeHandleRequest$json = {
  '1': 'ChangeHandleRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'new_handle', '3': 2, '4': 1, '5': 9, '10': 'newHandle'},
  ],
};

/// Descriptor for `ChangeHandleRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List changeHandleRequestDescriptor = $convert.base64Decode(
    'ChNDaGFuZ2VIYW5kbGVSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbXBvdG'
    'VuY3lLZXkSHQoKbmV3X2hhbmRsZRgCIAEoCVIJbmV3SGFuZGxl');

@$core.Deprecated('Use changeHandleResponseDescriptor instead')
const ChangeHandleResponse$json = {
  '1': 'ChangeHandleResponse',
  '2': [
    {
      '1': 'profile',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.Profile',
      '10': 'profile'
    },
  ],
};

/// Descriptor for `ChangeHandleResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List changeHandleResponseDescriptor = $convert.base64Decode(
    'ChRDaGFuZ2VIYW5kbGVSZXNwb25zZRI2Cgdwcm9maWxlGAEgASgLMhwuZHplcm90aC5pZGVudG'
    'l0eS52MS5Qcm9maWxlUgdwcm9maWxl');

@$core.Deprecated('Use deleteAccountRequestDescriptor instead')
const DeleteAccountRequest$json = {
  '1': 'DeleteAccountRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `DeleteAccountRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteAccountRequestDescriptor = $convert.base64Decode(
    'ChREZWxldGVBY2NvdW50UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5');

@$core.Deprecated('Use deleteAccountResponseDescriptor instead')
const DeleteAccountResponse$json = {
  '1': 'DeleteAccountResponse',
  '2': [
    {
      '1': 'deletion_requested_at',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'deletionRequestedAt'
    },
  ],
};

/// Descriptor for `DeleteAccountResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteAccountResponseDescriptor = $convert.base64Decode(
    'ChVEZWxldGVBY2NvdW50UmVzcG9uc2USTgoVZGVsZXRpb25fcmVxdWVzdGVkX2F0GAEgASgLMh'
    'ouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFITZGVsZXRpb25SZXF1ZXN0ZWRBdA==');

@$core.Deprecated('Use requestAccountExportRequestDescriptor instead')
const RequestAccountExportRequest$json = {
  '1': 'RequestAccountExportRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'format',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.ExportFormat',
      '10': 'format'
    },
  ],
};

/// Descriptor for `RequestAccountExportRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestAccountExportRequestDescriptor =
    $convert.base64Decode(
        'ChtSZXF1ZXN0QWNjb3VudEV4cG9ydFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
        '5pZGVtcG90ZW5jeUtleRI5CgZmb3JtYXQYAiABKA4yIS5kemVyb3RoLmlkZW50aXR5LnYxLkV4'
        'cG9ydEZvcm1hdFIGZm9ybWF0');

@$core.Deprecated('Use requestAccountExportResponseDescriptor instead')
const RequestAccountExportResponse$json = {
  '1': 'RequestAccountExportResponse',
  '2': [
    {'1': 'export_id', '3': 1, '4': 1, '5': 9, '10': 'exportId'},
    {
      '1': 'status',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.ExportStatus',
      '10': 'status'
    },
    {
      '1': 'format',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.ExportFormat',
      '10': 'format'
    },
  ],
};

/// Descriptor for `RequestAccountExportResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestAccountExportResponseDescriptor = $convert.base64Decode(
    'ChxSZXF1ZXN0QWNjb3VudEV4cG9ydFJlc3BvbnNlEhsKCWV4cG9ydF9pZBgBIAEoCVIIZXhwb3'
    'J0SWQSOQoGc3RhdHVzGAIgASgOMiEuZHplcm90aC5pZGVudGl0eS52MS5FeHBvcnRTdGF0dXNS'
    'BnN0YXR1cxI5CgZmb3JtYXQYAyABKA4yIS5kemVyb3RoLmlkZW50aXR5LnYxLkV4cG9ydEZvcm'
    '1hdFIGZm9ybWF0');

@$core.Deprecated('Use getAccountExportRequestDescriptor instead')
const GetAccountExportRequest$json = {
  '1': 'GetAccountExportRequest',
  '2': [
    {'1': 'export_id', '3': 1, '4': 1, '5': 9, '10': 'exportId'},
  ],
};

/// Descriptor for `GetAccountExportRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAccountExportRequestDescriptor =
    $convert.base64Decode(
        'ChdHZXRBY2NvdW50RXhwb3J0UmVxdWVzdBIbCglleHBvcnRfaWQYASABKAlSCGV4cG9ydElk');

@$core.Deprecated('Use getAccountExportResponseDescriptor instead')
const GetAccountExportResponse$json = {
  '1': 'GetAccountExportResponse',
  '2': [
    {'1': 'export_id', '3': 1, '4': 1, '5': 9, '10': 'exportId'},
    {
      '1': 'status',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.ExportStatus',
      '10': 'status'
    },
    {'1': 'download_url', '3': 3, '4': 1, '5': 9, '10': 'downloadUrl'},
    {
      '1': 'download_url_expires_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'downloadUrlExpiresAt'
    },
    {
      '1': 'expires_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
    {
      '1': 'format',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.ExportFormat',
      '10': 'format'
    },
  ],
};

/// Descriptor for `GetAccountExportResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAccountExportResponseDescriptor = $convert.base64Decode(
    'ChhHZXRBY2NvdW50RXhwb3J0UmVzcG9uc2USGwoJZXhwb3J0X2lkGAEgASgJUghleHBvcnRJZB'
    'I5CgZzdGF0dXMYAiABKA4yIS5kemVyb3RoLmlkZW50aXR5LnYxLkV4cG9ydFN0YXR1c1IGc3Rh'
    'dHVzEiEKDGRvd25sb2FkX3VybBgDIAEoCVILZG93bmxvYWRVcmwSUQoXZG93bmxvYWRfdXJsX2'
    'V4cGlyZXNfYXQYBCABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUhRkb3dubG9hZFVy'
    'bEV4cGlyZXNBdBI5CgpleHBpcmVzX2F0GAUgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdG'
    'FtcFIJZXhwaXJlc0F0EjkKBmZvcm1hdBgGIAEoDjIhLmR6ZXJvdGguaWRlbnRpdHkudjEuRXhw'
    'b3J0Rm9ybWF0UgZmb3JtYXQ=');

@$core.Deprecated('Use getCreatorInsightsRequestDescriptor instead')
const GetCreatorInsightsRequest$json = {
  '1': 'GetCreatorInsightsRequest',
  '2': [
    {'1': 'window_days', '3': 1, '4': 1, '5': 5, '10': 'windowDays'},
  ],
};

/// Descriptor for `GetCreatorInsightsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCreatorInsightsRequestDescriptor =
    $convert.base64Decode(
        'ChlHZXRDcmVhdG9ySW5zaWdodHNSZXF1ZXN0Eh8KC3dpbmRvd19kYXlzGAEgASgFUgp3aW5kb3'
        'dEYXlz');

@$core.Deprecated('Use creatorInsightsTotalsDescriptor instead')
const CreatorInsightsTotals$json = {
  '1': 'CreatorInsightsTotals',
  '2': [
    {'1': 'impressions', '3': 1, '4': 1, '5': 3, '10': 'impressions'},
    {'1': 'engagements', '3': 2, '4': 1, '5': 3, '10': 'engagements'},
    {'1': 'followers_gained', '3': 3, '4': 1, '5': 3, '10': 'followersGained'},
    {'1': 'followers_lost', '3': 4, '4': 1, '5': 3, '10': 'followersLost'},
  ],
};

/// Descriptor for `CreatorInsightsTotals`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List creatorInsightsTotalsDescriptor = $convert.base64Decode(
    'ChVDcmVhdG9ySW5zaWdodHNUb3RhbHMSIAoLaW1wcmVzc2lvbnMYASABKANSC2ltcHJlc3Npb2'
    '5zEiAKC2VuZ2FnZW1lbnRzGAIgASgDUgtlbmdhZ2VtZW50cxIpChBmb2xsb3dlcnNfZ2FpbmVk'
    'GAMgASgDUg9mb2xsb3dlcnNHYWluZWQSJQoOZm9sbG93ZXJzX2xvc3QYBCABKANSDWZvbGxvd2'
    'Vyc0xvc3Q=');

@$core.Deprecated('Use creatorInsightsDayDescriptor instead')
const CreatorInsightsDay$json = {
  '1': 'CreatorInsightsDay',
  '2': [
    {'1': 'date', '3': 1, '4': 1, '5': 9, '10': 'date'},
    {'1': 'impressions', '3': 2, '4': 1, '5': 3, '10': 'impressions'},
    {'1': 'engagements', '3': 3, '4': 1, '5': 3, '10': 'engagements'},
    {'1': 'followers_gained', '3': 4, '4': 1, '5': 3, '10': 'followersGained'},
    {'1': 'followers_lost', '3': 5, '4': 1, '5': 3, '10': 'followersLost'},
  ],
};

/// Descriptor for `CreatorInsightsDay`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List creatorInsightsDayDescriptor = $convert.base64Decode(
    'ChJDcmVhdG9ySW5zaWdodHNEYXkSEgoEZGF0ZRgBIAEoCVIEZGF0ZRIgCgtpbXByZXNzaW9ucx'
    'gCIAEoA1ILaW1wcmVzc2lvbnMSIAoLZW5nYWdlbWVudHMYAyABKANSC2VuZ2FnZW1lbnRzEikK'
    'EGZvbGxvd2Vyc19nYWluZWQYBCABKANSD2ZvbGxvd2Vyc0dhaW5lZBIlCg5mb2xsb3dlcnNfbG'
    '9zdBgFIAEoA1INZm9sbG93ZXJzTG9zdA==');

@$core.Deprecated('Use creatorTopPostDescriptor instead')
const CreatorTopPost$json = {
  '1': 'CreatorTopPost',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {
      '1': 'created_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'view_count', '3': 4, '4': 1, '5': 3, '10': 'viewCount'},
    {'1': 'like_count', '3': 5, '4': 1, '5': 3, '10': 'likeCount'},
    {'1': 'repost_count', '3': 6, '4': 1, '5': 3, '10': 'repostCount'},
    {'1': 'reply_count', '3': 7, '4': 1, '5': 3, '10': 'replyCount'},
    {'1': 'quote_count', '3': 8, '4': 1, '5': 3, '10': 'quoteCount'},
    {'1': 'thumb_url', '3': 9, '4': 1, '5': 9, '10': 'thumbUrl'},
  ],
};

/// Descriptor for `CreatorTopPost`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List creatorTopPostDescriptor = $convert.base64Decode(
    'Cg5DcmVhdG9yVG9wUG9zdBIXCgdwb3N0X2lkGAEgASgJUgZwb3N0SWQSEgoEdGV4dBgCIAEoCV'
    'IEdGV4dBI5CgpjcmVhdGVkX2F0GAMgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJ'
    'Y3JlYXRlZEF0Eh0KCnZpZXdfY291bnQYBCABKANSCXZpZXdDb3VudBIdCgpsaWtlX2NvdW50GA'
    'UgASgDUglsaWtlQ291bnQSIQoMcmVwb3N0X2NvdW50GAYgASgDUgtyZXBvc3RDb3VudBIfCgty'
    'ZXBseV9jb3VudBgHIAEoA1IKcmVwbHlDb3VudBIfCgtxdW90ZV9jb3VudBgIIAEoA1IKcXVvdG'
    'VDb3VudBIbCgl0aHVtYl91cmwYCSABKAlSCHRodW1iVXJs');

@$core.Deprecated('Use getCreatorInsightsResponseDescriptor instead')
const GetCreatorInsightsResponse$json = {
  '1': 'GetCreatorInsightsResponse',
  '2': [
    {'1': 'window_days', '3': 1, '4': 1, '5': 5, '10': 'windowDays'},
    {
      '1': 'current',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.CreatorInsightsTotals',
      '10': 'current'
    },
    {
      '1': 'previous',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.identity.v1.CreatorInsightsTotals',
      '10': 'previous'
    },
    {
      '1': 'days',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.CreatorInsightsDay',
      '10': 'days'
    },
    {
      '1': 'top_posts',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.CreatorTopPost',
      '10': 'topPosts'
    },
    {
      '1': 'impressions_change_pct',
      '3': 6,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'impressionsChangePct',
      '17': true
    },
    {
      '1': 'engagements_change_pct',
      '3': 7,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'engagementsChangePct',
      '17': true
    },
  ],
  '8': [
    {'1': '_impressions_change_pct'},
    {'1': '_engagements_change_pct'},
  ],
};

/// Descriptor for `GetCreatorInsightsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCreatorInsightsResponseDescriptor = $convert.base64Decode(
    'ChpHZXRDcmVhdG9ySW5zaWdodHNSZXNwb25zZRIfCgt3aW5kb3dfZGF5cxgBIAEoBVIKd2luZG'
    '93RGF5cxJECgdjdXJyZW50GAIgASgLMiouZHplcm90aC5pZGVudGl0eS52MS5DcmVhdG9ySW5z'
    'aWdodHNUb3RhbHNSB2N1cnJlbnQSRgoIcHJldmlvdXMYAyABKAsyKi5kemVyb3RoLmlkZW50aX'
    'R5LnYxLkNyZWF0b3JJbnNpZ2h0c1RvdGFsc1IIcHJldmlvdXMSOwoEZGF5cxgEIAMoCzInLmR6'
    'ZXJvdGguaWRlbnRpdHkudjEuQ3JlYXRvckluc2lnaHRzRGF5UgRkYXlzEkAKCXRvcF9wb3N0cx'
    'gFIAMoCzIjLmR6ZXJvdGguaWRlbnRpdHkudjEuQ3JlYXRvclRvcFBvc3RSCHRvcFBvc3RzEjkK'
    'FmltcHJlc3Npb25zX2NoYW5nZV9wY3QYBiABKAFIAFIUaW1wcmVzc2lvbnNDaGFuZ2VQY3SIAQ'
    'ESOQoWZW5nYWdlbWVudHNfY2hhbmdlX3BjdBgHIAEoAUgBUhRlbmdhZ2VtZW50c0NoYW5nZVBj'
    'dIgBAUIZChdfaW1wcmVzc2lvbnNfY2hhbmdlX3BjdEIZChdfZW5nYWdlbWVudHNfY2hhbmdlX3'
    'BjdA==');

@$core.Deprecated('Use signInMethodDescriptor instead')
const SignInMethod$json = {
  '1': 'SignInMethod',
  '2': [
    {'1': 'provider_id', '3': 1, '4': 1, '5': 9, '10': 'providerId'},
    {'1': 'email', '3': 2, '4': 1, '5': 9, '10': 'email'},
    {
      '1': 'state',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.SignInMethodState',
      '10': 'state'
    },
    {'1': 'current', '3': 4, '4': 1, '5': 8, '10': 'current'},
    {'1': 'method_ref', '3': 5, '4': 1, '5': 9, '10': 'methodRef'},
  ],
};

/// Descriptor for `SignInMethod`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List signInMethodDescriptor = $convert.base64Decode(
    'CgxTaWduSW5NZXRob2QSHwoLcHJvdmlkZXJfaWQYASABKAlSCnByb3ZpZGVySWQSFAoFZW1haW'
    'wYAiABKAlSBWVtYWlsEjwKBXN0YXRlGAMgASgOMiYuZHplcm90aC5pZGVudGl0eS52MS5TaWdu'
    'SW5NZXRob2RTdGF0ZVIFc3RhdGUSGAoHY3VycmVudBgEIAEoCFIHY3VycmVudBIdCgptZXRob2'
    'RfcmVmGAUgASgJUgltZXRob2RSZWY=');

@$core.Deprecated('Use listSignInMethodsRequestDescriptor instead')
const ListSignInMethodsRequest$json = {
  '1': 'ListSignInMethodsRequest',
  '2': [
    {'1': 'limit', '3': 1, '4': 1, '5': 5, '10': 'limit'},
    {'1': 'cursor', '3': 2, '4': 1, '5': 9, '10': 'cursor'},
  ],
};

/// Descriptor for `ListSignInMethodsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSignInMethodsRequestDescriptor =
    $convert.base64Decode(
        'ChhMaXN0U2lnbkluTWV0aG9kc1JlcXVlc3QSFAoFbGltaXQYASABKAVSBWxpbWl0EhYKBmN1cn'
        'NvchgCIAEoCVIGY3Vyc29y');

@$core.Deprecated('Use listSignInMethodsResponseDescriptor instead')
const ListSignInMethodsResponse$json = {
  '1': 'ListSignInMethodsResponse',
  '2': [
    {
      '1': 'methods',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.SignInMethod',
      '10': 'methods'
    },
    {'1': 'next_cursor', '3': 2, '4': 1, '5': 9, '10': 'nextCursor'},
  ],
};

/// Descriptor for `ListSignInMethodsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSignInMethodsResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0U2lnbkluTWV0aG9kc1Jlc3BvbnNlEjsKB21ldGhvZHMYASADKAsyIS5kemVyb3RoLm'
    'lkZW50aXR5LnYxLlNpZ25Jbk1ldGhvZFIHbWV0aG9kcxIfCgtuZXh0X2N1cnNvchgCIAEoCVIK'
    'bmV4dEN1cnNvcg==');

@$core.Deprecated('Use confirmSignInMethodsRequestDescriptor instead')
const ConfirmSignInMethodsRequest$json = {
  '1': 'ConfirmSignInMethodsRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'method_refs', '3': 2, '4': 3, '5': 9, '10': 'methodRefs'},
  ],
};

/// Descriptor for `ConfirmSignInMethodsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List confirmSignInMethodsRequestDescriptor =
    $convert.base64Decode(
        'ChtDb25maXJtU2lnbkluTWV0aG9kc1JlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
        '5pZGVtcG90ZW5jeUtleRIfCgttZXRob2RfcmVmcxgCIAMoCVIKbWV0aG9kUmVmcw==');

@$core.Deprecated('Use confirmSignInMethodsResponseDescriptor instead')
const ConfirmSignInMethodsResponse$json = {
  '1': 'ConfirmSignInMethodsResponse',
  '2': [
    {
      '1': 'methods',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.SignInMethod',
      '10': 'methods'
    },
  ],
};

/// Descriptor for `ConfirmSignInMethodsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List confirmSignInMethodsResponseDescriptor =
    $convert.base64Decode(
        'ChxDb25maXJtU2lnbkluTWV0aG9kc1Jlc3BvbnNlEjsKB21ldGhvZHMYASADKAsyIS5kemVyb3'
        'RoLmlkZW50aXR5LnYxLlNpZ25Jbk1ldGhvZFIHbWV0aG9kcw==');

@$core.Deprecated('Use removeSignInMethodRequestDescriptor instead')
const RemoveSignInMethodRequest$json = {
  '1': 'RemoveSignInMethodRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'method_ref', '3': 2, '4': 1, '5': 9, '10': 'methodRef'},
  ],
};

/// Descriptor for `RemoveSignInMethodRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeSignInMethodRequestDescriptor =
    $convert.base64Decode(
        'ChlSZW1vdmVTaWduSW5NZXRob2RSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
        'RlbXBvdGVuY3lLZXkSHQoKbWV0aG9kX3JlZhgCIAEoCVIJbWV0aG9kUmVm');

@$core.Deprecated('Use endOtherSessionsRequestDescriptor instead')
const EndOtherSessionsRequest$json = {
  '1': 'EndOtherSessionsRequest',
  '2': [
    {
      '1': 'reason',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.EndSessionsReason',
      '10': 'reason'
    },
  ],
};

/// Descriptor for `EndOtherSessionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List endOtherSessionsRequestDescriptor =
    $convert.base64Decode(
        'ChdFbmRPdGhlclNlc3Npb25zUmVxdWVzdBI+CgZyZWFzb24YASABKA4yJi5kemVyb3RoLmlkZW'
        '50aXR5LnYxLkVuZFNlc3Npb25zUmVhc29uUgZyZWFzb24=');

@$core.Deprecated('Use listSessionsRequestDescriptor instead')
const ListSessionsRequest$json = {
  '1': 'ListSessionsRequest',
};

/// Descriptor for `ListSessionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSessionsRequestDescriptor =
    $convert.base64Decode('ChNMaXN0U2Vzc2lvbnNSZXF1ZXN0');

@$core.Deprecated('Use listSessionsResponseDescriptor instead')
const ListSessionsResponse$json = {
  '1': 'ListSessionsResponse',
  '2': [
    {
      '1': 'sessions',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.AccountSession',
      '10': 'sessions'
    },
  ],
};

/// Descriptor for `ListSessionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSessionsResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0U2Vzc2lvbnNSZXNwb25zZRI/CghzZXNzaW9ucxgBIAMoCzIjLmR6ZXJvdGguaWRlbn'
    'RpdHkudjEuQWNjb3VudFNlc3Npb25SCHNlc3Npb25z');

@$core.Deprecated('Use accountSessionDescriptor instead')
const AccountSession$json = {
  '1': 'AccountSession',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'platform',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.identity.v1.SessionPlatform',
      '10': 'platform'
    },
    {
      '1': 'signed_in_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'signedInAt'
    },
    {
      '1': 'last_seen_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastSeenAt'
    },
    {'1': 'current', '3': 5, '4': 1, '5': 8, '10': 'current'},
  ],
};

/// Descriptor for `AccountSession`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List accountSessionDescriptor = $convert.base64Decode(
    'Cg5BY2NvdW50U2Vzc2lvbhIOCgJpZBgBIAEoCVICaWQSQAoIcGxhdGZvcm0YAiABKA4yJC5kem'
    'Vyb3RoLmlkZW50aXR5LnYxLlNlc3Npb25QbGF0Zm9ybVIIcGxhdGZvcm0SPAoMc2lnbmVkX2lu'
    'X2F0GAMgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKc2lnbmVkSW5BdBI8CgxsYX'
    'N0X3NlZW5fYXQYBCABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgpsYXN0U2VlbkF0'
    'EhgKB2N1cnJlbnQYBSABKAhSB2N1cnJlbnQ=');

@$core.Deprecated('Use endSessionRequestDescriptor instead')
const EndSessionRequest$json = {
  '1': 'EndSessionRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
  ],
};

/// Descriptor for `EndSessionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List endSessionRequestDescriptor = $convert.base64Decode(
    'ChFFbmRTZXNzaW9uUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW9uSWQ=');

@$core.Deprecated('Use endSessionResponseDescriptor instead')
const EndSessionResponse$json = {
  '1': 'EndSessionResponse',
};

/// Descriptor for `EndSessionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List endSessionResponseDescriptor =
    $convert.base64Decode('ChJFbmRTZXNzaW9uUmVzcG9uc2U=');

@$core.Deprecated('Use endOtherSessionsResponseDescriptor instead')
const EndOtherSessionsResponse$json = {
  '1': 'EndOtherSessionsResponse',
  '2': [
    {
      '1': 'sessions_valid_after',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'sessionsValidAfter'
    },
  ],
};

/// Descriptor for `EndOtherSessionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List endOtherSessionsResponseDescriptor =
    $convert.base64Decode(
        'ChhFbmRPdGhlclNlc3Npb25zUmVzcG9uc2USTAoUc2Vzc2lvbnNfdmFsaWRfYWZ0ZXIYASABKA'
        'syGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUhJzZXNzaW9uc1ZhbGlkQWZ0ZXI=');

@$core.Deprecated('Use removeSignInMethodResponseDescriptor instead')
const RemoveSignInMethodResponse$json = {
  '1': 'RemoveSignInMethodResponse',
  '2': [
    {
      '1': 'methods',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.identity.v1.SignInMethod',
      '10': 'methods'
    },
    {
      '1': 'other_sessions_ended',
      '3': 2,
      '4': 1,
      '5': 8,
      '10': 'otherSessionsEnded'
    },
  ],
};

/// Descriptor for `RemoveSignInMethodResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeSignInMethodResponseDescriptor =
    $convert.base64Decode(
        'ChpSZW1vdmVTaWduSW5NZXRob2RSZXNwb25zZRI7CgdtZXRob2RzGAEgAygLMiEuZHplcm90aC'
        '5pZGVudGl0eS52MS5TaWduSW5NZXRob2RSB21ldGhvZHMSMAoUb3RoZXJfc2Vzc2lvbnNfZW5k'
        'ZWQYAiABKAhSEm90aGVyU2Vzc2lvbnNFbmRlZA==');

const $core.Map<$core.String, $core.dynamic> IdentityServiceBase$json = {
  '1': 'IdentityService',
  '2': [
    {
      '1': 'CreateProfile',
      '2': '.dzeroth.identity.v1.CreateProfileRequest',
      '3': '.dzeroth.identity.v1.CreateProfileResponse'
    },
    {
      '1': 'CheckHandleAvailability',
      '2': '.dzeroth.identity.v1.CheckHandleAvailabilityRequest',
      '3': '.dzeroth.identity.v1.CheckHandleAvailabilityResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SuggestHandles',
      '2': '.dzeroth.identity.v1.SuggestHandlesRequest',
      '3': '.dzeroth.identity.v1.SuggestHandlesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetMe',
      '2': '.dzeroth.identity.v1.GetMeRequest',
      '3': '.dzeroth.identity.v1.GetMeResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetProfile',
      '2': '.dzeroth.identity.v1.GetProfileRequest',
      '3': '.dzeroth.identity.v1.GetProfileResponse',
      '4': {'34': 1},
    },
    {
      '1': 'UpdateProfile',
      '2': '.dzeroth.identity.v1.UpdateProfileRequest',
      '3': '.dzeroth.identity.v1.UpdateProfileResponse'
    },
    {
      '1': 'ChangeHandle',
      '2': '.dzeroth.identity.v1.ChangeHandleRequest',
      '3': '.dzeroth.identity.v1.ChangeHandleResponse'
    },
    {
      '1': 'DeleteAccount',
      '2': '.dzeroth.identity.v1.DeleteAccountRequest',
      '3': '.dzeroth.identity.v1.DeleteAccountResponse'
    },
    {
      '1': 'RequestAccountExport',
      '2': '.dzeroth.identity.v1.RequestAccountExportRequest',
      '3': '.dzeroth.identity.v1.RequestAccountExportResponse'
    },
    {
      '1': 'GetAccountExport',
      '2': '.dzeroth.identity.v1.GetAccountExportRequest',
      '3': '.dzeroth.identity.v1.GetAccountExportResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetCreatorInsights',
      '2': '.dzeroth.identity.v1.GetCreatorInsightsRequest',
      '3': '.dzeroth.identity.v1.GetCreatorInsightsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListSignInMethods',
      '2': '.dzeroth.identity.v1.ListSignInMethodsRequest',
      '3': '.dzeroth.identity.v1.ListSignInMethodsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ConfirmSignInMethods',
      '2': '.dzeroth.identity.v1.ConfirmSignInMethodsRequest',
      '3': '.dzeroth.identity.v1.ConfirmSignInMethodsResponse'
    },
    {
      '1': 'RemoveSignInMethod',
      '2': '.dzeroth.identity.v1.RemoveSignInMethodRequest',
      '3': '.dzeroth.identity.v1.RemoveSignInMethodResponse'
    },
    {
      '1': 'EndOtherSessions',
      '2': '.dzeroth.identity.v1.EndOtherSessionsRequest',
      '3': '.dzeroth.identity.v1.EndOtherSessionsResponse'
    },
    {
      '1': 'ListSessions',
      '2': '.dzeroth.identity.v1.ListSessionsRequest',
      '3': '.dzeroth.identity.v1.ListSessionsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'EndSession',
      '2': '.dzeroth.identity.v1.EndSessionRequest',
      '3': '.dzeroth.identity.v1.EndSessionResponse'
    },
  ],
};

@$core.Deprecated('Use identityServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    IdentityServiceBase$messageJson = {
  '.dzeroth.identity.v1.CreateProfileRequest': CreateProfileRequest$json,
  '.dzeroth.identity.v1.CreateProfileResponse': CreateProfileResponse$json,
  '.dzeroth.identity.v1.Profile': Profile$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.identity.v1.SocialLink': SocialLink$json,
  '.dzeroth.identity.v1.CheckHandleAvailabilityRequest':
      CheckHandleAvailabilityRequest$json,
  '.dzeroth.identity.v1.CheckHandleAvailabilityResponse':
      CheckHandleAvailabilityResponse$json,
  '.dzeroth.identity.v1.SuggestHandlesRequest': SuggestHandlesRequest$json,
  '.dzeroth.identity.v1.SuggestHandlesResponse': SuggestHandlesResponse$json,
  '.dzeroth.identity.v1.GetMeRequest': GetMeRequest$json,
  '.dzeroth.identity.v1.GetMeResponse': GetMeResponse$json,
  '.dzeroth.common.v1.HomeTab': $1.HomeTab$json,
  '.dzeroth.identity.v1.GetProfileRequest': GetProfileRequest$json,
  '.dzeroth.identity.v1.GetProfileResponse': GetProfileResponse$json,
  '.dzeroth.identity.v1.UpdateProfileRequest': UpdateProfileRequest$json,
  '.dzeroth.identity.v1.UpdateProfileResponse': UpdateProfileResponse$json,
  '.dzeroth.identity.v1.ChangeHandleRequest': ChangeHandleRequest$json,
  '.dzeroth.identity.v1.ChangeHandleResponse': ChangeHandleResponse$json,
  '.dzeroth.identity.v1.DeleteAccountRequest': DeleteAccountRequest$json,
  '.dzeroth.identity.v1.DeleteAccountResponse': DeleteAccountResponse$json,
  '.dzeroth.identity.v1.RequestAccountExportRequest':
      RequestAccountExportRequest$json,
  '.dzeroth.identity.v1.RequestAccountExportResponse':
      RequestAccountExportResponse$json,
  '.dzeroth.identity.v1.GetAccountExportRequest': GetAccountExportRequest$json,
  '.dzeroth.identity.v1.GetAccountExportResponse':
      GetAccountExportResponse$json,
  '.dzeroth.identity.v1.GetCreatorInsightsRequest':
      GetCreatorInsightsRequest$json,
  '.dzeroth.identity.v1.GetCreatorInsightsResponse':
      GetCreatorInsightsResponse$json,
  '.dzeroth.identity.v1.CreatorInsightsTotals': CreatorInsightsTotals$json,
  '.dzeroth.identity.v1.CreatorInsightsDay': CreatorInsightsDay$json,
  '.dzeroth.identity.v1.CreatorTopPost': CreatorTopPost$json,
  '.dzeroth.identity.v1.ListSignInMethodsRequest':
      ListSignInMethodsRequest$json,
  '.dzeroth.identity.v1.ListSignInMethodsResponse':
      ListSignInMethodsResponse$json,
  '.dzeroth.identity.v1.SignInMethod': SignInMethod$json,
  '.dzeroth.identity.v1.ConfirmSignInMethodsRequest':
      ConfirmSignInMethodsRequest$json,
  '.dzeroth.identity.v1.ConfirmSignInMethodsResponse':
      ConfirmSignInMethodsResponse$json,
  '.dzeroth.identity.v1.RemoveSignInMethodRequest':
      RemoveSignInMethodRequest$json,
  '.dzeroth.identity.v1.RemoveSignInMethodResponse':
      RemoveSignInMethodResponse$json,
  '.dzeroth.identity.v1.EndOtherSessionsRequest': EndOtherSessionsRequest$json,
  '.dzeroth.identity.v1.EndOtherSessionsResponse':
      EndOtherSessionsResponse$json,
  '.dzeroth.identity.v1.ListSessionsRequest': ListSessionsRequest$json,
  '.dzeroth.identity.v1.ListSessionsResponse': ListSessionsResponse$json,
  '.dzeroth.identity.v1.AccountSession': AccountSession$json,
  '.dzeroth.identity.v1.EndSessionRequest': EndSessionRequest$json,
  '.dzeroth.identity.v1.EndSessionResponse': EndSessionResponse$json,
};

/// Descriptor for `IdentityService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List identityServiceDescriptor = $convert.base64Decode(
    'Cg9JZGVudGl0eVNlcnZpY2USZgoNQ3JlYXRlUHJvZmlsZRIpLmR6ZXJvdGguaWRlbnRpdHkudj'
    'EuQ3JlYXRlUHJvZmlsZVJlcXVlc3QaKi5kemVyb3RoLmlkZW50aXR5LnYxLkNyZWF0ZVByb2Zp'
    'bGVSZXNwb25zZRKJAQoXQ2hlY2tIYW5kbGVBdmFpbGFiaWxpdHkSMy5kemVyb3RoLmlkZW50aX'
    'R5LnYxLkNoZWNrSGFuZGxlQXZhaWxhYmlsaXR5UmVxdWVzdBo0LmR6ZXJvdGguaWRlbnRpdHku'
    'djEuQ2hlY2tIYW5kbGVBdmFpbGFiaWxpdHlSZXNwb25zZSIDkAIBEm4KDlN1Z2dlc3RIYW5kbG'
    'VzEiouZHplcm90aC5pZGVudGl0eS52MS5TdWdnZXN0SGFuZGxlc1JlcXVlc3QaKy5kemVyb3Ro'
    'LmlkZW50aXR5LnYxLlN1Z2dlc3RIYW5kbGVzUmVzcG9uc2UiA5ACARJTCgVHZXRNZRIhLmR6ZX'
    'JvdGguaWRlbnRpdHkudjEuR2V0TWVSZXF1ZXN0GiIuZHplcm90aC5pZGVudGl0eS52MS5HZXRN'
    'ZVJlc3BvbnNlIgOQAgESYgoKR2V0UHJvZmlsZRImLmR6ZXJvdGguaWRlbnRpdHkudjEuR2V0UH'
    'JvZmlsZVJlcXVlc3QaJy5kemVyb3RoLmlkZW50aXR5LnYxLkdldFByb2ZpbGVSZXNwb25zZSID'
    'kAIBEmYKDVVwZGF0ZVByb2ZpbGUSKS5kemVyb3RoLmlkZW50aXR5LnYxLlVwZGF0ZVByb2ZpbG'
    'VSZXF1ZXN0GiouZHplcm90aC5pZGVudGl0eS52MS5VcGRhdGVQcm9maWxlUmVzcG9uc2USYwoM'
    'Q2hhbmdlSGFuZGxlEiguZHplcm90aC5pZGVudGl0eS52MS5DaGFuZ2VIYW5kbGVSZXF1ZXN0Gi'
    'kuZHplcm90aC5pZGVudGl0eS52MS5DaGFuZ2VIYW5kbGVSZXNwb25zZRJmCg1EZWxldGVBY2Nv'
    'dW50EikuZHplcm90aC5pZGVudGl0eS52MS5EZWxldGVBY2NvdW50UmVxdWVzdBoqLmR6ZXJvdG'
    'guaWRlbnRpdHkudjEuRGVsZXRlQWNjb3VudFJlc3BvbnNlEnsKFFJlcXVlc3RBY2NvdW50RXhw'
    'b3J0EjAuZHplcm90aC5pZGVudGl0eS52MS5SZXF1ZXN0QWNjb3VudEV4cG9ydFJlcXVlc3QaMS'
    '5kemVyb3RoLmlkZW50aXR5LnYxLlJlcXVlc3RBY2NvdW50RXhwb3J0UmVzcG9uc2USdAoQR2V0'
    'QWNjb3VudEV4cG9ydBIsLmR6ZXJvdGguaWRlbnRpdHkudjEuR2V0QWNjb3VudEV4cG9ydFJlcX'
    'Vlc3QaLS5kemVyb3RoLmlkZW50aXR5LnYxLkdldEFjY291bnRFeHBvcnRSZXNwb25zZSIDkAIB'
    'EnoKEkdldENyZWF0b3JJbnNpZ2h0cxIuLmR6ZXJvdGguaWRlbnRpdHkudjEuR2V0Q3JlYXRvck'
    'luc2lnaHRzUmVxdWVzdBovLmR6ZXJvdGguaWRlbnRpdHkudjEuR2V0Q3JlYXRvckluc2lnaHRz'
    'UmVzcG9uc2UiA5ACARJ3ChFMaXN0U2lnbkluTWV0aG9kcxItLmR6ZXJvdGguaWRlbnRpdHkudj'
    'EuTGlzdFNpZ25Jbk1ldGhvZHNSZXF1ZXN0Gi4uZHplcm90aC5pZGVudGl0eS52MS5MaXN0U2ln'
    'bkluTWV0aG9kc1Jlc3BvbnNlIgOQAgESewoUQ29uZmlybVNpZ25Jbk1ldGhvZHMSMC5kemVyb3'
    'RoLmlkZW50aXR5LnYxLkNvbmZpcm1TaWduSW5NZXRob2RzUmVxdWVzdBoxLmR6ZXJvdGguaWRl'
    'bnRpdHkudjEuQ29uZmlybVNpZ25Jbk1ldGhvZHNSZXNwb25zZRJ1ChJSZW1vdmVTaWduSW5NZX'
    'Rob2QSLi5kemVyb3RoLmlkZW50aXR5LnYxLlJlbW92ZVNpZ25Jbk1ldGhvZFJlcXVlc3QaLy5k'
    'emVyb3RoLmlkZW50aXR5LnYxLlJlbW92ZVNpZ25Jbk1ldGhvZFJlc3BvbnNlEm8KEEVuZE90aG'
    'VyU2Vzc2lvbnMSLC5kemVyb3RoLmlkZW50aXR5LnYxLkVuZE90aGVyU2Vzc2lvbnNSZXF1ZXN0'
    'Gi0uZHplcm90aC5pZGVudGl0eS52MS5FbmRPdGhlclNlc3Npb25zUmVzcG9uc2USaAoMTGlzdF'
    'Nlc3Npb25zEiguZHplcm90aC5pZGVudGl0eS52MS5MaXN0U2Vzc2lvbnNSZXF1ZXN0GikuZHpl'
    'cm90aC5pZGVudGl0eS52MS5MaXN0U2Vzc2lvbnNSZXNwb25zZSIDkAIBEl0KCkVuZFNlc3Npb2'
    '4SJi5kemVyb3RoLmlkZW50aXR5LnYxLkVuZFNlc3Npb25SZXF1ZXN0GicuZHplcm90aC5pZGVu'
    'dGl0eS52MS5FbmRTZXNzaW9uUmVzcG9uc2U=');
