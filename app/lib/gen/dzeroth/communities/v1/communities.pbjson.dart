// This is a generated file - do not edit.
//
// Generated from dzeroth/communities/v1/communities.proto.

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

import '../../common/v1/common.pbjson.dart' as $2;
import '../../graph/v1/graph.pbjson.dart' as $1;

@$core.Deprecated('Use communityRoleDescriptor instead')
const CommunityRole$json = {
  '1': 'CommunityRole',
  '2': [
    {'1': 'COMMUNITY_ROLE_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_ROLE_OWNER', '2': 1},
    {'1': 'COMMUNITY_ROLE_MODERATOR', '2': 2},
    {'1': 'COMMUNITY_ROLE_MEMBER', '2': 3},
    {'1': 'COMMUNITY_ROLE_BANNED', '2': 4},
    {'1': 'COMMUNITY_ROLE_NONE', '2': 5},
    {'1': 'COMMUNITY_ROLE_REQUESTED', '2': 6},
  ],
};

/// Descriptor for `CommunityRole`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityRoleDescriptor = $convert.base64Decode(
    'Cg1Db21tdW5pdHlSb2xlEh4KGkNPTU1VTklUWV9ST0xFX1VOU1BFQ0lGSUVEEAASGAoUQ09NTV'
    'VOSVRZX1JPTEVfT1dORVIQARIcChhDT01NVU5JVFlfUk9MRV9NT0RFUkFUT1IQAhIZChVDT01N'
    'VU5JVFlfUk9MRV9NRU1CRVIQAxIZChVDT01NVU5JVFlfUk9MRV9CQU5ORUQQBBIXChNDT01NVU'
    '5JVFlfUk9MRV9OT05FEAUSHAoYQ09NTVVOSVRZX1JPTEVfUkVRVUVTVEVEEAY=');

@$core.Deprecated('Use communityStatusDescriptor instead')
const CommunityStatus$json = {
  '1': 'CommunityStatus',
  '2': [
    {'1': 'COMMUNITY_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_STATUS_ACTIVE', '2': 1},
    {'1': 'COMMUNITY_STATUS_ARCHIVED', '2': 2},
    {'1': 'COMMUNITY_STATUS_SUSPENDED', '2': 3},
  ],
};

/// Descriptor for `CommunityStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityStatusDescriptor = $convert.base64Decode(
    'Cg9Db21tdW5pdHlTdGF0dXMSIAocQ09NTVVOSVRZX1NUQVRVU19VTlNQRUNJRklFRBAAEhsKF0'
    'NPTU1VTklUWV9TVEFUVVNfQUNUSVZFEAESHQoZQ09NTVVOSVRZX1NUQVRVU19BUkNISVZFRBAC'
    'Eh4KGkNPTU1VTklUWV9TVEFUVVNfU1VTUEVOREVEEAM=');

@$core.Deprecated('Use communityVisibilityDescriptor instead')
const CommunityVisibility$json = {
  '1': 'CommunityVisibility',
  '2': [
    {'1': 'COMMUNITY_VISIBILITY_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_VISIBILITY_PUBLIC', '2': 1},
    {'1': 'COMMUNITY_VISIBILITY_PRIVATE', '2': 2},
  ],
};

/// Descriptor for `CommunityVisibility`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityVisibilityDescriptor = $convert.base64Decode(
    'ChNDb21tdW5pdHlWaXNpYmlsaXR5EiQKIENPTU1VTklUWV9WSVNJQklMSVRZX1VOU1BFQ0lGSU'
    'VEEAASHwobQ09NTVVOSVRZX1ZJU0lCSUxJVFlfUFVCTElDEAESIAocQ09NTVVOSVRZX1ZJU0lC'
    'SUxJVFlfUFJJVkFURRAC');

@$core.Deprecated('Use communityCategoryDescriptor instead')
const CommunityCategory$json = {
  '1': 'CommunityCategory',
  '2': [
    {'1': 'COMMUNITY_CATEGORY_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_CATEGORY_SPORTS', '2': 1},
    {'1': 'COMMUNITY_CATEGORY_TECH', '2': 2},
    {'1': 'COMMUNITY_CATEGORY_FOOD', '2': 3},
    {'1': 'COMMUNITY_CATEGORY_ART', '2': 4},
    {'1': 'COMMUNITY_CATEGORY_MUSIC', '2': 5},
    {'1': 'COMMUNITY_CATEGORY_GAMING', '2': 6},
    {'1': 'COMMUNITY_CATEGORY_LEARNING', '2': 7},
    {'1': 'COMMUNITY_CATEGORY_OTHER', '2': 8},
  ],
};

/// Descriptor for `CommunityCategory`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityCategoryDescriptor = $convert.base64Decode(
    'ChFDb21tdW5pdHlDYXRlZ29yeRIiCh5DT01NVU5JVFlfQ0FURUdPUllfVU5TUEVDSUZJRUQQAB'
    'IdChlDT01NVU5JVFlfQ0FURUdPUllfU1BPUlRTEAESGwoXQ09NTVVOSVRZX0NBVEVHT1JZX1RF'
    'Q0gQAhIbChdDT01NVU5JVFlfQ0FURUdPUllfRk9PRBADEhoKFkNPTU1VTklUWV9DQVRFR09SWV'
    '9BUlQQBBIcChhDT01NVU5JVFlfQ0FURUdPUllfTVVTSUMQBRIdChlDT01NVU5JVFlfQ0FURUdP'
    'UllfR0FNSU5HEAYSHwobQ09NTVVOSVRZX0NBVEVHT1JZX0xFQVJOSU5HEAcSHAoYQ09NTVVOSV'
    'RZX0NBVEVHT1JZX09USEVSEAg=');

@$core.Deprecated('Use communityDirectorySortDescriptor instead')
const CommunityDirectorySort$json = {
  '1': 'CommunityDirectorySort',
  '2': [
    {'1': 'COMMUNITY_DIRECTORY_SORT_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_DIRECTORY_SORT_TOP', '2': 1},
    {'1': 'COMMUNITY_DIRECTORY_SORT_NEW', '2': 2},
  ],
};

/// Descriptor for `CommunityDirectorySort`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityDirectorySortDescriptor = $convert.base64Decode(
    'ChZDb21tdW5pdHlEaXJlY3RvcnlTb3J0EigKJENPTU1VTklUWV9ESVJFQ1RPUllfU09SVF9VTl'
    'NQRUNJRklFRBAAEiAKHENPTU1VTklUWV9ESVJFQ1RPUllfU09SVF9UT1AQARIgChxDT01NVU5J'
    'VFlfRElSRUNUT1JZX1NPUlRfTkVXEAI=');

@$core.Deprecated('Use communityMemberFilterDescriptor instead')
const CommunityMemberFilter$json = {
  '1': 'CommunityMemberFilter',
  '2': [
    {'1': 'COMMUNITY_MEMBER_FILTER_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_MEMBER_FILTER_JOINED', '2': 1},
    {'1': 'COMMUNITY_MEMBER_FILTER_BANNED', '2': 2},
    {'1': 'COMMUNITY_MEMBER_FILTER_MODERATORS', '2': 3},
    {'1': 'COMMUNITY_MEMBER_FILTER_REQUESTED', '2': 4},
  ],
};

/// Descriptor for `CommunityMemberFilter`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityMemberFilterDescriptor = $convert.base64Decode(
    'ChVDb21tdW5pdHlNZW1iZXJGaWx0ZXISJwojQ09NTVVOSVRZX01FTUJFUl9GSUxURVJfVU5TUE'
    'VDSUZJRUQQABIiCh5DT01NVU5JVFlfTUVNQkVSX0ZJTFRFUl9KT0lORUQQARIiCh5DT01NVU5J'
    'VFlfTUVNQkVSX0ZJTFRFUl9CQU5ORUQQAhImCiJDT01NVU5JVFlfTUVNQkVSX0ZJTFRFUl9NT0'
    'RFUkFUT1JTEAMSJQohQ09NTVVOSVRZX01FTUJFUl9GSUxURVJfUkVRVUVTVEVEEAQ=');

@$core.Deprecated('Use memberRoleActionDescriptor instead')
const MemberRoleAction$json = {
  '1': 'MemberRoleAction',
  '2': [
    {'1': 'MEMBER_ROLE_ACTION_UNSPECIFIED', '2': 0},
    {'1': 'MEMBER_ROLE_ACTION_BAN', '2': 1},
    {'1': 'MEMBER_ROLE_ACTION_UNBAN', '2': 2},
    {'1': 'MEMBER_ROLE_ACTION_MAKE_MODERATOR', '2': 3},
    {'1': 'MEMBER_ROLE_ACTION_REMOVE_MODERATOR', '2': 4},
    {'1': 'MEMBER_ROLE_ACTION_REMOVE_MEMBER', '2': 5},
    {'1': 'MEMBER_ROLE_ACTION_TRANSFER_OWNERSHIP', '2': 6},
    {'1': 'MEMBER_ROLE_ACTION_APPROVE_REQUEST', '2': 7},
    {'1': 'MEMBER_ROLE_ACTION_DECLINE_REQUEST', '2': 8},
  ],
};

/// Descriptor for `MemberRoleAction`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List memberRoleActionDescriptor = $convert.base64Decode(
    'ChBNZW1iZXJSb2xlQWN0aW9uEiIKHk1FTUJFUl9ST0xFX0FDVElPTl9VTlNQRUNJRklFRBAAEh'
    'oKFk1FTUJFUl9ST0xFX0FDVElPTl9CQU4QARIcChhNRU1CRVJfUk9MRV9BQ1RJT05fVU5CQU4Q'
    'AhIlCiFNRU1CRVJfUk9MRV9BQ1RJT05fTUFLRV9NT0RFUkFUT1IQAxInCiNNRU1CRVJfUk9MRV'
    '9BQ1RJT05fUkVNT1ZFX01PREVSQVRPUhAEEiQKIE1FTUJFUl9ST0xFX0FDVElPTl9SRU1PVkVf'
    'TUVNQkVSEAUSKQolTUVNQkVSX1JPTEVfQUNUSU9OX1RSQU5TRkVSX09XTkVSU0hJUBAGEiYKIk'
    '1FTUJFUl9ST0xFX0FDVElPTl9BUFBST1ZFX1JFUVVFU1QQBxImCiJNRU1CRVJfUk9MRV9BQ1RJ'
    'T05fREVDTElORV9SRVFVRVNUEAg=');

@$core.Deprecated('Use moderationLogActionDescriptor instead')
const ModerationLogAction$json = {
  '1': 'ModerationLogAction',
  '2': [
    {'1': 'MODERATION_LOG_ACTION_UNSPECIFIED', '2': 0},
    {'1': 'MODERATION_LOG_ACTION_HIDE', '2': 1},
    {'1': 'MODERATION_LOG_ACTION_RESTORE', '2': 2},
    {'1': 'MODERATION_LOG_ACTION_BAN', '2': 3},
    {'1': 'MODERATION_LOG_ACTION_UNBAN', '2': 4},
    {'1': 'MODERATION_LOG_ACTION_MAKE_MODERATOR', '2': 5},
    {'1': 'MODERATION_LOG_ACTION_REMOVE_MODERATOR', '2': 6},
    {'1': 'MODERATION_LOG_ACTION_EDIT', '2': 7},
    {'1': 'MODERATION_LOG_ACTION_MODERATOR_LEFT', '2': 8},
    {'1': 'MODERATION_LOG_ACTION_OWNER_HANDOVER', '2': 9},
    {'1': 'MODERATION_LOG_ACTION_REMOVE_MEMBER', '2': 10},
    {'1': 'MODERATION_LOG_ACTION_PIN', '2': 11},
    {'1': 'MODERATION_LOG_ACTION_UNPIN', '2': 12},
    {'1': 'MODERATION_LOG_ACTION_APPROVE_REQUEST', '2': 13},
    {'1': 'MODERATION_LOG_ACTION_DECLINE_REQUEST', '2': 14},
    {'1': 'MODERATION_LOG_ACTION_APPROVE_POST', '2': 15},
    {'1': 'MODERATION_LOG_ACTION_DECLINE_POST', '2': 16},
  ],
};

/// Descriptor for `ModerationLogAction`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List moderationLogActionDescriptor = $convert.base64Decode(
    'ChNNb2RlcmF0aW9uTG9nQWN0aW9uEiUKIU1PREVSQVRJT05fTE9HX0FDVElPTl9VTlNQRUNJRk'
    'lFRBAAEh4KGk1PREVSQVRJT05fTE9HX0FDVElPTl9ISURFEAESIQodTU9ERVJBVElPTl9MT0df'
    'QUNUSU9OX1JFU1RPUkUQAhIdChlNT0RFUkFUSU9OX0xPR19BQ1RJT05fQkFOEAMSHwobTU9ERV'
    'JBVElPTl9MT0dfQUNUSU9OX1VOQkFOEAQSKAokTU9ERVJBVElPTl9MT0dfQUNUSU9OX01BS0Vf'
    'TU9ERVJBVE9SEAUSKgomTU9ERVJBVElPTl9MT0dfQUNUSU9OX1JFTU9WRV9NT0RFUkFUT1IQBh'
    'IeChpNT0RFUkFUSU9OX0xPR19BQ1RJT05fRURJVBAHEigKJE1PREVSQVRJT05fTE9HX0FDVElP'
    'Tl9NT0RFUkFUT1JfTEVGVBAIEigKJE1PREVSQVRJT05fTE9HX0FDVElPTl9PV05FUl9IQU5ET1'
    'ZFUhAJEicKI01PREVSQVRJT05fTE9HX0FDVElPTl9SRU1PVkVfTUVNQkVSEAoSHQoZTU9ERVJB'
    'VElPTl9MT0dfQUNUSU9OX1BJThALEh8KG01PREVSQVRJT05fTE9HX0FDVElPTl9VTlBJThAMEi'
    'kKJU1PREVSQVRJT05fTE9HX0FDVElPTl9BUFBST1ZFX1JFUVVFU1QQDRIpCiVNT0RFUkFUSU9O'
    'X0xPR19BQ1RJT05fREVDTElORV9SRVFVRVNUEA4SJgoiTU9ERVJBVElPTl9MT0dfQUNUSU9OX0'
    'FQUFJPVkVfUE9TVBAPEiYKIk1PREVSQVRJT05fTE9HX0FDVElPTl9ERUNMSU5FX1BPU1QQEA==');

@$core.Deprecated('Use communityPostApprovalDescriptor instead')
const CommunityPostApproval$json = {
  '1': 'CommunityPostApproval',
  '2': [
    {'1': 'COMMUNITY_POST_APPROVAL_UNSPECIFIED', '2': 0},
    {'1': 'COMMUNITY_POST_APPROVAL_OFF', '2': 1},
    {'1': 'COMMUNITY_POST_APPROVAL_NEW_MEMBERS', '2': 2},
    {'1': 'COMMUNITY_POST_APPROVAL_ALL', '2': 3},
  ],
};

/// Descriptor for `CommunityPostApproval`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List communityPostApprovalDescriptor = $convert.base64Decode(
    'ChVDb21tdW5pdHlQb3N0QXBwcm92YWwSJwojQ09NTVVOSVRZX1BPU1RfQVBQUk9WQUxfVU5TUE'
    'VDSUZJRUQQABIfChtDT01NVU5JVFlfUE9TVF9BUFBST1ZBTF9PRkYQARInCiNDT01NVU5JVFlf'
    'UE9TVF9BUFBST1ZBTF9ORVdfTUVNQkVSUxACEh8KG0NPTU1VTklUWV9QT1NUX0FQUFJPVkFMX0'
    'FMTBAD');

@$core.Deprecated('Use communityRuleDescriptor instead')
const CommunityRule$json = {
  '1': 'CommunityRule',
  '2': [
    {'1': 'title', '3': 1, '4': 1, '5': 9, '10': 'title'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `CommunityRule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List communityRuleDescriptor = $convert.base64Decode(
    'Cg1Db21tdW5pdHlSdWxlEhQKBXRpdGxlGAEgASgJUgV0aXRsZRISCgR0ZXh0GAIgASgJUgR0ZX'
    'h0');

@$core.Deprecated('Use communityRuleListDescriptor instead')
const CommunityRuleList$json = {
  '1': 'CommunityRuleList',
  '2': [
    {
      '1': 'rules',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRule',
      '10': 'rules'
    },
  ],
};

/// Descriptor for `CommunityRuleList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List communityRuleListDescriptor = $convert.base64Decode(
    'ChFDb21tdW5pdHlSdWxlTGlzdBI7CgVydWxlcxgBIAMoCzIlLmR6ZXJvdGguY29tbXVuaXRpZX'
    'MudjEuQ29tbXVuaXR5UnVsZVIFcnVsZXM=');

@$core.Deprecated('Use communityDescriptor instead')
const Community$json = {
  '1': 'Community',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'description', '3': 3, '4': 1, '5': 9, '10': 'description'},
    {'1': 'member_count', '3': 4, '4': 1, '5': 3, '10': 'memberCount'},
    {
      '1': 'status',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityStatus',
      '10': 'status'
    },
    {
      '1': 'visibility',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityVisibility',
      '10': 'visibility'
    },
    {
      '1': 'viewer_role',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityRole',
      '10': 'viewerRole'
    },
    {
      '1': 'created_at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'category',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityCategory',
      '10': 'category'
    },
    {'1': 'avatar_url', '3': 10, '4': 1, '5': 9, '10': 'avatarUrl'},
    {'1': 'avatar_thumb_url', '3': 11, '4': 1, '5': 9, '10': 'avatarThumbUrl'},
    {'1': 'pinned_post_ids', '3': 12, '4': 3, '5': 9, '10': 'pinnedPostIds'},
    {
      '1': 'pending_request_count',
      '3': 13,
      '4': 1,
      '5': 3,
      '10': 'pendingRequestCount'
    },
    {
      '1': 'post_approval',
      '3': 14,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityPostApproval',
      '10': 'postApproval'
    },
    {'1': 'new_post_count', '3': 15, '4': 1, '5': 5, '10': 'newPostCount'},
    {'1': 'plans_this_week', '3': 16, '4': 1, '5': 5, '10': 'plansThisWeek'},
  ],
};

/// Descriptor for `Community`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List communityDescriptor = $convert.base64Decode(
    'CglDb21tdW5pdHkSIQoMY29tbXVuaXR5X2lkGAEgASgJUgtjb21tdW5pdHlJZBISCgRuYW1lGA'
    'IgASgJUgRuYW1lEiAKC2Rlc2NyaXB0aW9uGAMgASgJUgtkZXNjcmlwdGlvbhIhCgxtZW1iZXJf'
    'Y291bnQYBCABKANSC21lbWJlckNvdW50Ej8KBnN0YXR1cxgFIAEoDjInLmR6ZXJvdGguY29tbX'
    'VuaXRpZXMudjEuQ29tbXVuaXR5U3RhdHVzUgZzdGF0dXMSSwoKdmlzaWJpbGl0eRgGIAEoDjIr'
    'LmR6ZXJvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5VmlzaWJpbGl0eVIKdmlzaWJpbGl0eR'
    'JGCgt2aWV3ZXJfcm9sZRgHIAEoDjIlLmR6ZXJvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5'
    'Um9sZVIKdmlld2VyUm9sZRI5CgpjcmVhdGVkX2F0GAggASgLMhouZ29vZ2xlLnByb3RvYnVmLl'
    'RpbWVzdGFtcFIJY3JlYXRlZEF0EkUKCGNhdGVnb3J5GAkgASgOMikuZHplcm90aC5jb21tdW5p'
    'dGllcy52MS5Db21tdW5pdHlDYXRlZ29yeVIIY2F0ZWdvcnkSHQoKYXZhdGFyX3VybBgKIAEoCV'
    'IJYXZhdGFyVXJsEigKEGF2YXRhcl90aHVtYl91cmwYCyABKAlSDmF2YXRhclRodW1iVXJsEiYK'
    'D3Bpbm5lZF9wb3N0X2lkcxgMIAMoCVINcGlubmVkUG9zdElkcxIyChVwZW5kaW5nX3JlcXVlc3'
    'RfY291bnQYDSABKANSE3BlbmRpbmdSZXF1ZXN0Q291bnQSUgoNcG9zdF9hcHByb3ZhbBgOIAEo'
    'DjItLmR6ZXJvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5UG9zdEFwcHJvdmFsUgxwb3N0QX'
    'Bwcm92YWwSJAoObmV3X3Bvc3RfY291bnQYDyABKAVSDG5ld1Bvc3RDb3VudBImCg9wbGFuc190'
    'aGlzX3dlZWsYECABKAVSDXBsYW5zVGhpc1dlZWs=');

@$core.Deprecated('Use communitySeenDescriptor instead')
const CommunitySeen$json = {
  '1': 'CommunitySeen',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `CommunitySeen`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List communitySeenDescriptor = $convert.base64Decode(
    'Cg1Db21tdW5pdHlTZWVuEiEKDGNvbW11bml0eV9pZBgBIAEoCVILY29tbXVuaXR5SWQSFwoHcG'
    '9zdF9pZBgCIAEoCVIGcG9zdElk');

@$core.Deprecated('Use communityMemberDescriptor instead')
const CommunityMember$json = {
  '1': 'CommunityMember',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'user'
    },
    {
      '1': 'role',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityRole',
      '10': 'role'
    },
  ],
};

/// Descriptor for `CommunityMember`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List communityMemberDescriptor = $convert.base64Decode(
    'Cg9Db21tdW5pdHlNZW1iZXISMgoEdXNlchgBIAEoCzIeLmR6ZXJvdGguZ3JhcGgudjEuVXNlck'
    'xpc3RJdGVtUgR1c2VyEjkKBHJvbGUYAiABKA4yJS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkNv'
    'bW11bml0eVJvbGVSBHJvbGU=');

@$core.Deprecated('Use moderationLogEntryDescriptor instead')
const ModerationLogEntry$json = {
  '1': 'ModerationLogEntry',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 3, '10': 'seq'},
    {
      '1': 'at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'at'
    },
    {
      '1': 'action',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.ModerationLogAction',
      '10': 'action'
    },
    {
      '1': 'actor',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'actor'
    },
    {'1': 'actor_deleted', '3': 5, '4': 1, '5': 8, '10': 'actorDeleted'},
    {
      '1': 'target',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'target'
    },
    {'1': 'target_deleted', '3': 7, '4': 1, '5': 8, '10': 'targetDeleted'},
    {'1': 'post_id', '3': 8, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'reason', '3': 9, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `ModerationLogEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List moderationLogEntryDescriptor = $convert.base64Decode(
    'ChJNb2RlcmF0aW9uTG9nRW50cnkSEAoDc2VxGAEgASgDUgNzZXESKgoCYXQYAiABKAsyGi5nb2'
    '9nbGUucHJvdG9idWYuVGltZXN0YW1wUgJhdBJDCgZhY3Rpb24YAyABKA4yKy5kemVyb3RoLmNv'
    'bW11bml0aWVzLnYxLk1vZGVyYXRpb25Mb2dBY3Rpb25SBmFjdGlvbhI3CgVhY3RvchgEIAEoCz'
    'IhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvclNuYXBzaG90UgVhY3RvchIjCg1hY3Rvcl9kZWxl'
    'dGVkGAUgASgIUgxhY3RvckRlbGV0ZWQSOQoGdGFyZ2V0GAYgASgLMiEuZHplcm90aC5jb21tb2'
    '4udjEuQXV0aG9yU25hcHNob3RSBnRhcmdldBIlCg50YXJnZXRfZGVsZXRlZBgHIAEoCFINdGFy'
    'Z2V0RGVsZXRlZBIXCgdwb3N0X2lkGAggASgJUgZwb3N0SWQSFgoGcmVhc29uGAkgASgJUgZyZW'
    'Fzb24=');

@$core.Deprecated('Use createCommunityRequestDescriptor instead')
const CreateCommunityRequest$json = {
  '1': 'CreateCommunityRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'description', '3': 3, '4': 1, '5': 9, '10': 'description'},
    {
      '1': 'rules',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRule',
      '10': 'rules'
    },
    {
      '1': 'category',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityCategory',
      '10': 'category'
    },
    {
      '1': 'visibility',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityVisibility',
      '10': 'visibility'
    },
  ],
};

/// Descriptor for `CreateCommunityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createCommunityRequestDescriptor = $convert.base64Decode(
    'ChZDcmVhdGVDb21tdW5pdHlSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSEgoEbmFtZRgCIAEoCVIEbmFtZRIgCgtkZXNjcmlwdGlvbhgDIAEoCVILZGVz'
    'Y3JpcHRpb24SOwoFcnVsZXMYBCADKAsyJS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkNvbW11bm'
    'l0eVJ1bGVSBXJ1bGVzEkUKCGNhdGVnb3J5GAUgASgOMikuZHplcm90aC5jb21tdW5pdGllcy52'
    'MS5Db21tdW5pdHlDYXRlZ29yeVIIY2F0ZWdvcnkSSwoKdmlzaWJpbGl0eRgGIAEoDjIrLmR6ZX'
    'JvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5VmlzaWJpbGl0eVIKdmlzaWJpbGl0eQ==');

@$core.Deprecated('Use createCommunityResponseDescriptor instead')
const CreateCommunityResponse$json = {
  '1': 'CreateCommunityResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
    {
      '1': 'rules',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRule',
      '10': 'rules'
    },
  ],
};

/// Descriptor for `CreateCommunityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createCommunityResponseDescriptor = $convert.base64Decode(
    'ChdDcmVhdGVDb21tdW5pdHlSZXNwb25zZRI/Cgljb21tdW5pdHkYASABKAsyIS5kemVyb3RoLm'
    'NvbW11bml0aWVzLnYxLkNvbW11bml0eVIJY29tbXVuaXR5EjsKBXJ1bGVzGAIgAygLMiUuZHpl'
    'cm90aC5jb21tdW5pdGllcy52MS5Db21tdW5pdHlSdWxlUgVydWxlcw==');

@$core.Deprecated('Use updateCommunityRequestDescriptor instead')
const UpdateCommunityRequest$json = {
  '1': 'UpdateCommunityRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '9': 0, '10': 'name', '17': true},
    {
      '1': 'description',
      '3': 4,
      '4': 1,
      '5': 9,
      '9': 1,
      '10': 'description',
      '17': true
    },
    {
      '1': 'rules',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRuleList',
      '10': 'rules'
    },
    {
      '1': 'category',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityCategory',
      '9': 2,
      '10': 'category',
      '17': true
    },
    {
      '1': 'avatar_media_id',
      '3': 7,
      '4': 1,
      '5': 9,
      '9': 3,
      '10': 'avatarMediaId',
      '17': true
    },
    {
      '1': 'post_approval',
      '3': 8,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityPostApproval',
      '10': 'postApproval'
    },
  ],
  '8': [
    {'1': '_name'},
    {'1': '_description'},
    {'1': '_category'},
    {'1': '_avatar_media_id'},
  ],
};

/// Descriptor for `UpdateCommunityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateCommunityRequestDescriptor = $convert.base64Decode(
    'ChZVcGRhdGVDb21tdW5pdHlSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSIQoMY29tbXVuaXR5X2lkGAIgASgJUgtjb21tdW5pdHlJZBIXCgRuYW1lGAMg'
    'ASgJSABSBG5hbWWIAQESJQoLZGVzY3JpcHRpb24YBCABKAlIAVILZGVzY3JpcHRpb26IAQESPw'
    'oFcnVsZXMYBSABKAsyKS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkNvbW11bml0eVJ1bGVMaXN0'
    'UgVydWxlcxJKCghjYXRlZ29yeRgGIAEoDjIpLmR6ZXJvdGguY29tbXVuaXRpZXMudjEuQ29tbX'
    'VuaXR5Q2F0ZWdvcnlIAlIIY2F0ZWdvcnmIAQESKwoPYXZhdGFyX21lZGlhX2lkGAcgASgJSANS'
    'DWF2YXRhck1lZGlhSWSIAQESUgoNcG9zdF9hcHByb3ZhbBgIIAEoDjItLmR6ZXJvdGguY29tbX'
    'VuaXRpZXMudjEuQ29tbXVuaXR5UG9zdEFwcHJvdmFsUgxwb3N0QXBwcm92YWxCBwoFX25hbWVC'
    'DgoMX2Rlc2NyaXB0aW9uQgsKCV9jYXRlZ29yeUISChBfYXZhdGFyX21lZGlhX2lk');

@$core.Deprecated('Use updateCommunityResponseDescriptor instead')
const UpdateCommunityResponse$json = {
  '1': 'UpdateCommunityResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
    {
      '1': 'rules',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRule',
      '10': 'rules'
    },
  ],
};

/// Descriptor for `UpdateCommunityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateCommunityResponseDescriptor = $convert.base64Decode(
    'ChdVcGRhdGVDb21tdW5pdHlSZXNwb25zZRI/Cgljb21tdW5pdHkYASABKAsyIS5kemVyb3RoLm'
    'NvbW11bml0aWVzLnYxLkNvbW11bml0eVIJY29tbXVuaXR5EjsKBXJ1bGVzGAIgAygLMiUuZHpl'
    'cm90aC5jb21tdW5pdGllcy52MS5Db21tdW5pdHlSdWxlUgVydWxlcw==');

@$core.Deprecated('Use getCommunityRequestDescriptor instead')
const GetCommunityRequest$json = {
  '1': 'GetCommunityRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
  ],
};

/// Descriptor for `GetCommunityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCommunityRequestDescriptor = $convert.base64Decode(
    'ChNHZXRDb21tdW5pdHlSZXF1ZXN0EiEKDGNvbW11bml0eV9pZBgBIAEoCVILY29tbXVuaXR5SW'
    'Q=');

@$core.Deprecated('Use getCommunityResponseDescriptor instead')
const GetCommunityResponse$json = {
  '1': 'GetCommunityResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
    {
      '1': 'rules',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityRule',
      '10': 'rules'
    },
    {
      '1': 'owner',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'owner'
    },
    {
      '1': 'moderators',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'moderators'
    },
  ],
};

/// Descriptor for `GetCommunityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCommunityResponseDescriptor = $convert.base64Decode(
    'ChRHZXRDb21tdW5pdHlSZXNwb25zZRI/Cgljb21tdW5pdHkYASABKAsyIS5kemVyb3RoLmNvbW'
    '11bml0aWVzLnYxLkNvbW11bml0eVIJY29tbXVuaXR5EjsKBXJ1bGVzGAIgAygLMiUuZHplcm90'
    'aC5jb21tdW5pdGllcy52MS5Db21tdW5pdHlSdWxlUgVydWxlcxI0CgVvd25lchgDIAEoCzIeLm'
    'R6ZXJvdGguZ3JhcGgudjEuVXNlckxpc3RJdGVtUgVvd25lchI+Cgptb2RlcmF0b3JzGAQgAygL'
    'Mh4uZHplcm90aC5ncmFwaC52MS5Vc2VyTGlzdEl0ZW1SCm1vZGVyYXRvcnM=');

@$core.Deprecated('Use listCommunitiesRequestDescriptor instead')
const ListCommunitiesRequest$json = {
  '1': 'ListCommunitiesRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {
      '1': 'sort',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityDirectorySort',
      '10': 'sort'
    },
    {
      '1': 'category',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityCategory',
      '10': 'category'
    },
    {'1': 'include_activity', '3': 5, '4': 1, '5': 8, '10': 'includeActivity'},
  ],
};

/// Descriptor for `ListCommunitiesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommunitiesRequestDescriptor = $convert.base64Decode(
    'ChZMaXN0Q29tbXVuaXRpZXNSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZVNpemUSHQ'
    'oKcGFnZV90b2tlbhgCIAEoCVIJcGFnZVRva2VuEkIKBHNvcnQYAyABKA4yLi5kemVyb3RoLmNv'
    'bW11bml0aWVzLnYxLkNvbW11bml0eURpcmVjdG9yeVNvcnRSBHNvcnQSRQoIY2F0ZWdvcnkYBC'
    'ABKA4yKS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkNvbW11bml0eUNhdGVnb3J5UghjYXRlZ29y'
    'eRIpChBpbmNsdWRlX2FjdGl2aXR5GAUgASgIUg9pbmNsdWRlQWN0aXZpdHk=');

@$core.Deprecated('Use listCommunitiesResponseDescriptor instead')
const ListCommunitiesResponse$json = {
  '1': 'ListCommunitiesResponse',
  '2': [
    {
      '1': 'communities',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'communities'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListCommunitiesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommunitiesResponseDescriptor = $convert.base64Decode(
    'ChdMaXN0Q29tbXVuaXRpZXNSZXNwb25zZRJDCgtjb21tdW5pdGllcxgBIAMoCzIhLmR6ZXJvdG'
    'guY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5Ugtjb21tdW5pdGllcxImCg9uZXh0X3BhZ2VfdG9r'
    'ZW4YAiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use listMyCommunitiesRequestDescriptor instead')
const ListMyCommunitiesRequest$json = {
  '1': 'ListMyCommunitiesRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'include_activity', '3': 3, '4': 1, '5': 8, '10': 'includeActivity'},
    {
      '1': 'seen',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunitySeen',
      '10': 'seen'
    },
  ],
};

/// Descriptor for `ListMyCommunitiesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMyCommunitiesRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0TXlDb21tdW5pdGllc1JlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZR'
    'IdCgpwYWdlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4SKQoQaW5jbHVkZV9hY3Rpdml0eRgDIAEo'
    'CFIPaW5jbHVkZUFjdGl2aXR5EjkKBHNlZW4YBCADKAsyJS5kemVyb3RoLmNvbW11bml0aWVzLn'
    'YxLkNvbW11bml0eVNlZW5SBHNlZW4=');

@$core.Deprecated('Use listMyCommunitiesResponseDescriptor instead')
const ListMyCommunitiesResponse$json = {
  '1': 'ListMyCommunitiesResponse',
  '2': [
    {
      '1': 'communities',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'communities'
    },
    {'1': 'can_create', '3': 2, '4': 1, '5': 8, '10': 'canCreate'},
    {'1': 'next_page_token', '3': 3, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListMyCommunitiesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMyCommunitiesResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0TXlDb21tdW5pdGllc1Jlc3BvbnNlEkMKC2NvbW11bml0aWVzGAEgAygLMiEuZHplcm'
    '90aC5jb21tdW5pdGllcy52MS5Db21tdW5pdHlSC2NvbW11bml0aWVzEh0KCmNhbl9jcmVhdGUY'
    'AiABKAhSCWNhbkNyZWF0ZRImCg9uZXh0X3BhZ2VfdG9rZW4YAyABKAlSDW5leHRQYWdlVG9rZW'
    '4=');

@$core.Deprecated('Use joinCommunityRequestDescriptor instead')
const JoinCommunityRequest$json = {
  '1': 'JoinCommunityRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
  ],
};

/// Descriptor for `JoinCommunityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List joinCommunityRequestDescriptor = $convert.base64Decode(
    'ChRKb2luQ29tbXVuaXR5UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EiEKDGNvbW11bml0eV9pZBgCIAEoCVILY29tbXVuaXR5SWQ=');

@$core.Deprecated('Use joinCommunityResponseDescriptor instead')
const JoinCommunityResponse$json = {
  '1': 'JoinCommunityResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
  ],
};

/// Descriptor for `JoinCommunityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List joinCommunityResponseDescriptor = $convert.base64Decode(
    'ChVKb2luQ29tbXVuaXR5UmVzcG9uc2USPwoJY29tbXVuaXR5GAEgASgLMiEuZHplcm90aC5jb2'
    '1tdW5pdGllcy52MS5Db21tdW5pdHlSCWNvbW11bml0eQ==');

@$core.Deprecated('Use leaveCommunityRequestDescriptor instead')
const LeaveCommunityRequest$json = {
  '1': 'LeaveCommunityRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
  ],
};

/// Descriptor for `LeaveCommunityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List leaveCommunityRequestDescriptor = $convert.base64Decode(
    'ChVMZWF2ZUNvbW11bml0eVJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG'
    '90ZW5jeUtleRIhCgxjb21tdW5pdHlfaWQYAiABKAlSC2NvbW11bml0eUlk');

@$core.Deprecated('Use leaveCommunityResponseDescriptor instead')
const LeaveCommunityResponse$json = {
  '1': 'LeaveCommunityResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
  ],
};

/// Descriptor for `LeaveCommunityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List leaveCommunityResponseDescriptor =
    $convert.base64Decode(
        'ChZMZWF2ZUNvbW11bml0eVJlc3BvbnNlEj8KCWNvbW11bml0eRgBIAEoCzIhLmR6ZXJvdGguY2'
        '9tbXVuaXRpZXMudjEuQ29tbXVuaXR5Ugljb21tdW5pdHk=');

@$core.Deprecated('Use listCommunityMembersRequestDescriptor instead')
const ListCommunityMembersRequest$json = {
  '1': 'ListCommunityMembersRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {
      '1': 'filter',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityMemberFilter',
      '10': 'filter'
    },
    {'1': 'page_size', '3': 3, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListCommunityMembersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommunityMembersRequestDescriptor = $convert.base64Decode(
    'ChtMaXN0Q29tbXVuaXR5TWVtYmVyc1JlcXVlc3QSIQoMY29tbXVuaXR5X2lkGAEgASgJUgtjb2'
    '1tdW5pdHlJZBJFCgZmaWx0ZXIYAiABKA4yLS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkNvbW11'
    'bml0eU1lbWJlckZpbHRlclIGZmlsdGVyEhsKCXBhZ2Vfc2l6ZRgDIAEoBVIIcGFnZVNpemUSHQ'
    'oKcGFnZV90b2tlbhgEIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use listCommunityMembersResponseDescriptor instead')
const ListCommunityMembersResponse$json = {
  '1': 'ListCommunityMembersResponse',
  '2': [
    {
      '1': 'members',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityMember',
      '10': 'members'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListCommunityMembersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommunityMembersResponseDescriptor =
    $convert.base64Decode(
        'ChxMaXN0Q29tbXVuaXR5TWVtYmVyc1Jlc3BvbnNlEkEKB21lbWJlcnMYASADKAsyJy5kemVyb3'
        'RoLmNvbW11bml0aWVzLnYxLkNvbW11bml0eU1lbWJlclIHbWVtYmVycxImCg9uZXh0X3BhZ2Vf'
        'dG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use searchCommunityMembersRequestDescriptor instead')
const SearchCommunityMembersRequest$json = {
  '1': 'SearchCommunityMembersRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'prefix', '3': 2, '4': 1, '5': 9, '10': 'prefix'},
    {
      '1': 'filter',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityMemberFilter',
      '10': 'filter'
    },
    {'1': 'limit', '3': 4, '4': 1, '5': 5, '10': 'limit'},
  ],
};

/// Descriptor for `SearchCommunityMembersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchCommunityMembersRequestDescriptor = $convert.base64Decode(
    'Ch1TZWFyY2hDb21tdW5pdHlNZW1iZXJzUmVxdWVzdBIhCgxjb21tdW5pdHlfaWQYASABKAlSC2'
    'NvbW11bml0eUlkEhYKBnByZWZpeBgCIAEoCVIGcHJlZml4EkUKBmZpbHRlchgDIAEoDjItLmR6'
    'ZXJvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5TWVtYmVyRmlsdGVyUgZmaWx0ZXISFAoFbG'
    'ltaXQYBCABKAVSBWxpbWl0');

@$core.Deprecated('Use searchCommunityMembersResponseDescriptor instead')
const SearchCommunityMembersResponse$json = {
  '1': 'SearchCommunityMembersResponse',
  '2': [
    {
      '1': 'members',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.CommunityMember',
      '10': 'members'
    },
  ],
};

/// Descriptor for `SearchCommunityMembersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchCommunityMembersResponseDescriptor =
    $convert.base64Decode(
        'Ch5TZWFyY2hDb21tdW5pdHlNZW1iZXJzUmVzcG9uc2USQQoHbWVtYmVycxgBIAMoCzInLmR6ZX'
        'JvdGguY29tbXVuaXRpZXMudjEuQ29tbXVuaXR5TWVtYmVyUgdtZW1iZXJz');

@$core.Deprecated('Use hideCommunityPostRequestDescriptor instead')
const HideCommunityPostRequest$json = {
  '1': 'HideCommunityPostRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'post_id', '3': 3, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'reason', '3': 4, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `HideCommunityPostRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hideCommunityPostRequestDescriptor = $convert.base64Decode(
    'ChhIaWRlQ29tbXVuaXR5UG9zdFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZG'
    'VtcG90ZW5jeUtleRIhCgxjb21tdW5pdHlfaWQYAiABKAlSC2NvbW11bml0eUlkEhcKB3Bvc3Rf'
    'aWQYAyABKAlSBnBvc3RJZBIWCgZyZWFzb24YBCABKAlSBnJlYXNvbg==');

@$core.Deprecated('Use hideCommunityPostResponseDescriptor instead')
const HideCommunityPostResponse$json = {
  '1': 'HideCommunityPostResponse',
};

/// Descriptor for `HideCommunityPostResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hideCommunityPostResponseDescriptor =
    $convert.base64Decode('ChlIaWRlQ29tbXVuaXR5UG9zdFJlc3BvbnNl');

@$core.Deprecated('Use restoreCommunityPostRequestDescriptor instead')
const RestoreCommunityPostRequest$json = {
  '1': 'RestoreCommunityPostRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'post_id', '3': 3, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `RestoreCommunityPostRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List restoreCommunityPostRequestDescriptor =
    $convert.base64Decode(
        'ChtSZXN0b3JlQ29tbXVuaXR5UG9zdFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
        '5pZGVtcG90ZW5jeUtleRIhCgxjb21tdW5pdHlfaWQYAiABKAlSC2NvbW11bml0eUlkEhcKB3Bv'
        'c3RfaWQYAyABKAlSBnBvc3RJZA==');

@$core.Deprecated('Use restoreCommunityPostResponseDescriptor instead')
const RestoreCommunityPostResponse$json = {
  '1': 'RestoreCommunityPostResponse',
};

/// Descriptor for `RestoreCommunityPostResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List restoreCommunityPostResponseDescriptor =
    $convert.base64Decode('ChxSZXN0b3JlQ29tbXVuaXR5UG9zdFJlc3BvbnNl');

@$core.Deprecated('Use setMemberRoleRequestDescriptor instead')
const SetMemberRoleRequest$json = {
  '1': 'SetMemberRoleRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'user_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {
      '1': 'action',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.MemberRoleAction',
      '10': 'action'
    },
    {'1': 'reason', '3': 5, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `SetMemberRoleRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMemberRoleRequestDescriptor = $convert.base64Decode(
    'ChRTZXRNZW1iZXJSb2xlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EiEKDGNvbW11bml0eV9pZBgCIAEoCVILY29tbXVuaXR5SWQSHQoHdXNlcl9pZBgD'
    'IAEoCUIE6OAYAVIGdXNlcklkEkAKBmFjdGlvbhgEIAEoDjIoLmR6ZXJvdGguY29tbXVuaXRpZX'
    'MudjEuTWVtYmVyUm9sZUFjdGlvblIGYWN0aW9uEhYKBnJlYXNvbhgFIAEoCVIGcmVhc29u');

@$core.Deprecated('Use setMemberRoleResponseDescriptor instead')
const SetMemberRoleResponse$json = {
  '1': 'SetMemberRoleResponse',
  '2': [
    {
      '1': 'role',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.communities.v1.CommunityRole',
      '10': 'role'
    },
    {
      '1': 'community',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
  ],
};

/// Descriptor for `SetMemberRoleResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMemberRoleResponseDescriptor = $convert.base64Decode(
    'ChVTZXRNZW1iZXJSb2xlUmVzcG9uc2USOQoEcm9sZRgBIAEoDjIlLmR6ZXJvdGguY29tbXVuaX'
    'RpZXMudjEuQ29tbXVuaXR5Um9sZVIEcm9sZRI/Cgljb21tdW5pdHkYAiABKAsyIS5kemVyb3Ro'
    'LmNvbW11bml0aWVzLnYxLkNvbW11bml0eVIJY29tbXVuaXR5');

@$core.Deprecated('Use listModerationLogRequestDescriptor instead')
const ListModerationLogRequest$json = {
  '1': 'ListModerationLogRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListModerationLogRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listModerationLogRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0TW9kZXJhdGlvbkxvZ1JlcXVlc3QSIQoMY29tbXVuaXR5X2lkGAEgASgJUgtjb21tdW'
    '5pdHlJZBIbCglwYWdlX3NpemUYAiABKAVSCHBhZ2VTaXplEh0KCnBhZ2VfdG9rZW4YAyABKAlS'
    'CXBhZ2VUb2tlbg==');

@$core.Deprecated('Use listModerationLogResponseDescriptor instead')
const ListModerationLogResponse$json = {
  '1': 'ListModerationLogResponse',
  '2': [
    {
      '1': 'entries',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.ModerationLogEntry',
      '10': 'entries'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListModerationLogResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listModerationLogResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0TW9kZXJhdGlvbkxvZ1Jlc3BvbnNlEkQKB2VudHJpZXMYASADKAsyKi5kemVyb3RoLm'
    'NvbW11bml0aWVzLnYxLk1vZGVyYXRpb25Mb2dFbnRyeVIHZW50cmllcxImCg9uZXh0X3BhZ2Vf'
    'dG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use listHiddenCommunityPostsRequestDescriptor instead')
const ListHiddenCommunityPostsRequest$json = {
  '1': 'ListHiddenCommunityPostsRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListHiddenCommunityPostsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listHiddenCommunityPostsRequestDescriptor =
    $convert.base64Decode(
        'Ch9MaXN0SGlkZGVuQ29tbXVuaXR5UG9zdHNSZXF1ZXN0EiEKDGNvbW11bml0eV9pZBgBIAEoCV'
        'ILY29tbXVuaXR5SWQSGwoJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2Vu'
        'GAMgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use hiddenCommunityPostDescriptor instead')
const HiddenCommunityPost$json = {
  '1': 'HiddenCommunityPost',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'is_reply', '3': 2, '4': 1, '5': 8, '10': 'isReply'},
    {
      '1': 'hidden_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'hiddenAt'
    },
    {
      '1': 'hidden_by',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'hiddenBy'
    },
    {'1': 'hidden_by_deleted', '3': 5, '4': 1, '5': 8, '10': 'hiddenByDeleted'},
    {'1': 'reason', '3': 6, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `HiddenCommunityPost`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hiddenCommunityPostDescriptor = $convert.base64Decode(
    'ChNIaWRkZW5Db21tdW5pdHlQb3N0EhcKB3Bvc3RfaWQYASABKAlSBnBvc3RJZBIZCghpc19yZX'
    'BseRgCIAEoCFIHaXNSZXBseRI3CgloaWRkZW5fYXQYAyABKAsyGi5nb29nbGUucHJvdG9idWYu'
    'VGltZXN0YW1wUghoaWRkZW5BdBI+CgloaWRkZW5fYnkYBCABKAsyIS5kemVyb3RoLmNvbW1vbi'
    '52MS5BdXRob3JTbmFwc2hvdFIIaGlkZGVuQnkSKgoRaGlkZGVuX2J5X2RlbGV0ZWQYBSABKAhS'
    'D2hpZGRlbkJ5RGVsZXRlZBIWCgZyZWFzb24YBiABKAlSBnJlYXNvbg==');

@$core.Deprecated('Use listHiddenCommunityPostsResponseDescriptor instead')
const ListHiddenCommunityPostsResponse$json = {
  '1': 'ListHiddenCommunityPostsResponse',
  '2': [
    {
      '1': 'posts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.HiddenCommunityPost',
      '10': 'posts'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListHiddenCommunityPostsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listHiddenCommunityPostsResponseDescriptor =
    $convert.base64Decode(
        'CiBMaXN0SGlkZGVuQ29tbXVuaXR5UG9zdHNSZXNwb25zZRJBCgVwb3N0cxgBIAMoCzIrLmR6ZX'
        'JvdGguY29tbXVuaXRpZXMudjEuSGlkZGVuQ29tbXVuaXR5UG9zdFIFcG9zdHMSJgoPbmV4dF9w'
        'YWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2Vu');

@$core.Deprecated('Use listPendingCommunityPostsRequestDescriptor instead')
const ListPendingCommunityPostsRequest$json = {
  '1': 'ListPendingCommunityPostsRequest',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListPendingCommunityPostsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPendingCommunityPostsRequestDescriptor =
    $convert.base64Decode(
        'CiBMaXN0UGVuZGluZ0NvbW11bml0eVBvc3RzUmVxdWVzdBIhCgxjb21tdW5pdHlfaWQYASABKA'
        'lSC2NvbW11bml0eUlkEhsKCXBhZ2Vfc2l6ZRgCIAEoBVIIcGFnZVNpemUSHQoKcGFnZV90b2tl'
        'bhgDIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use pendingCommunityPostDescriptor instead')
const PendingCommunityPost$json = {
  '1': 'PendingCommunityPost',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'author',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'author'
    },
    {'1': 'text', '3': 3, '4': 1, '5': 9, '10': 'text'},
    {'1': 'media_count', '3': 4, '4': 1, '5': 5, '10': 'mediaCount'},
    {
      '1': 'created_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'is_quote', '3': 6, '4': 1, '5': 8, '10': 'isQuote'},
  ],
};

/// Descriptor for `PendingCommunityPost`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pendingCommunityPostDescriptor = $convert.base64Decode(
    'ChRQZW5kaW5nQ29tbXVuaXR5UG9zdBIXCgdwb3N0X2lkGAEgASgJUgZwb3N0SWQSOQoGYXV0aG'
    '9yGAIgASgLMiEuZHplcm90aC5jb21tb24udjEuQXV0aG9yU25hcHNob3RSBmF1dGhvchISCgR0'
    'ZXh0GAMgASgJUgR0ZXh0Eh8KC21lZGlhX2NvdW50GAQgASgFUgptZWRpYUNvdW50EjkKCmNyZW'
    'F0ZWRfYXQYBSABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQSGQoI'
    'aXNfcXVvdGUYBiABKAhSB2lzUXVvdGU=');

@$core.Deprecated('Use listPendingCommunityPostsResponseDescriptor instead')
const ListPendingCommunityPostsResponse$json = {
  '1': 'ListPendingCommunityPostsResponse',
  '2': [
    {
      '1': 'posts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.communities.v1.PendingCommunityPost',
      '10': 'posts'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListPendingCommunityPostsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPendingCommunityPostsResponseDescriptor =
    $convert.base64Decode(
        'CiFMaXN0UGVuZGluZ0NvbW11bml0eVBvc3RzUmVzcG9uc2USQgoFcG9zdHMYASADKAsyLC5kem'
        'Vyb3RoLmNvbW11bml0aWVzLnYxLlBlbmRpbmdDb21tdW5pdHlQb3N0UgVwb3N0cxImCg9uZXh0'
        'X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use decideCommunityPostRequestDescriptor instead')
const DecideCommunityPostRequest$json = {
  '1': 'DecideCommunityPostRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'post_id', '3': 3, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'approve', '3': 4, '4': 1, '5': 8, '10': 'approve'},
    {'1': 'reason', '3': 5, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `DecideCommunityPostRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List decideCommunityPostRequestDescriptor = $convert.base64Decode(
    'ChpEZWNpZGVDb21tdW5pdHlQb3N0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDm'
    'lkZW1wb3RlbmN5S2V5EiEKDGNvbW11bml0eV9pZBgCIAEoCVILY29tbXVuaXR5SWQSFwoHcG9z'
    'dF9pZBgDIAEoCVIGcG9zdElkEhgKB2FwcHJvdmUYBCABKAhSB2FwcHJvdmUSFgoGcmVhc29uGA'
    'UgASgJUgZyZWFzb24=');

@$core.Deprecated('Use decideCommunityPostResponseDescriptor instead')
const DecideCommunityPostResponse$json = {
  '1': 'DecideCommunityPostResponse',
};

/// Descriptor for `DecideCommunityPostResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List decideCommunityPostResponseDescriptor =
    $convert.base64Decode('ChtEZWNpZGVDb21tdW5pdHlQb3N0UmVzcG9uc2U=');

@$core.Deprecated('Use setCommunityPinRequestDescriptor instead')
const SetCommunityPinRequest$json = {
  '1': 'SetCommunityPinRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'community_id', '3': 2, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'post_id', '3': 3, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'pinned', '3': 4, '4': 1, '5': 8, '10': 'pinned'},
  ],
};

/// Descriptor for `SetCommunityPinRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setCommunityPinRequestDescriptor = $convert.base64Decode(
    'ChZTZXRDb21tdW5pdHlQaW5SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSIQoMY29tbXVuaXR5X2lkGAIgASgJUgtjb21tdW5pdHlJZBIXCgdwb3N0X2lk'
    'GAMgASgJUgZwb3N0SWQSFgoGcGlubmVkGAQgASgIUgZwaW5uZWQ=');

@$core.Deprecated('Use setCommunityPinResponseDescriptor instead')
const SetCommunityPinResponse$json = {
  '1': 'SetCommunityPinResponse',
  '2': [
    {
      '1': 'community',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.communities.v1.Community',
      '10': 'community'
    },
  ],
};

/// Descriptor for `SetCommunityPinResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setCommunityPinResponseDescriptor =
    $convert.base64Decode(
        'ChdTZXRDb21tdW5pdHlQaW5SZXNwb25zZRI/Cgljb21tdW5pdHkYASABKAsyIS5kemVyb3RoLm'
        'NvbW11bml0aWVzLnYxLkNvbW11bml0eVIJY29tbXVuaXR5');

const $core.Map<$core.String, $core.dynamic> CommunityServiceBase$json = {
  '1': 'CommunityService',
  '2': [
    {
      '1': 'CreateCommunity',
      '2': '.dzeroth.communities.v1.CreateCommunityRequest',
      '3': '.dzeroth.communities.v1.CreateCommunityResponse'
    },
    {
      '1': 'UpdateCommunity',
      '2': '.dzeroth.communities.v1.UpdateCommunityRequest',
      '3': '.dzeroth.communities.v1.UpdateCommunityResponse'
    },
    {
      '1': 'GetCommunity',
      '2': '.dzeroth.communities.v1.GetCommunityRequest',
      '3': '.dzeroth.communities.v1.GetCommunityResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListCommunities',
      '2': '.dzeroth.communities.v1.ListCommunitiesRequest',
      '3': '.dzeroth.communities.v1.ListCommunitiesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListMyCommunities',
      '2': '.dzeroth.communities.v1.ListMyCommunitiesRequest',
      '3': '.dzeroth.communities.v1.ListMyCommunitiesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'JoinCommunity',
      '2': '.dzeroth.communities.v1.JoinCommunityRequest',
      '3': '.dzeroth.communities.v1.JoinCommunityResponse'
    },
    {
      '1': 'LeaveCommunity',
      '2': '.dzeroth.communities.v1.LeaveCommunityRequest',
      '3': '.dzeroth.communities.v1.LeaveCommunityResponse'
    },
    {
      '1': 'ListCommunityMembers',
      '2': '.dzeroth.communities.v1.ListCommunityMembersRequest',
      '3': '.dzeroth.communities.v1.ListCommunityMembersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchCommunityMembers',
      '2': '.dzeroth.communities.v1.SearchCommunityMembersRequest',
      '3': '.dzeroth.communities.v1.SearchCommunityMembersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'HideCommunityPost',
      '2': '.dzeroth.communities.v1.HideCommunityPostRequest',
      '3': '.dzeroth.communities.v1.HideCommunityPostResponse'
    },
    {
      '1': 'RestoreCommunityPost',
      '2': '.dzeroth.communities.v1.RestoreCommunityPostRequest',
      '3': '.dzeroth.communities.v1.RestoreCommunityPostResponse'
    },
    {
      '1': 'SetMemberRole',
      '2': '.dzeroth.communities.v1.SetMemberRoleRequest',
      '3': '.dzeroth.communities.v1.SetMemberRoleResponse'
    },
    {
      '1': 'ListModerationLog',
      '2': '.dzeroth.communities.v1.ListModerationLogRequest',
      '3': '.dzeroth.communities.v1.ListModerationLogResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListHiddenCommunityPosts',
      '2': '.dzeroth.communities.v1.ListHiddenCommunityPostsRequest',
      '3': '.dzeroth.communities.v1.ListHiddenCommunityPostsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SetCommunityPin',
      '2': '.dzeroth.communities.v1.SetCommunityPinRequest',
      '3': '.dzeroth.communities.v1.SetCommunityPinResponse'
    },
    {
      '1': 'ListPendingCommunityPosts',
      '2': '.dzeroth.communities.v1.ListPendingCommunityPostsRequest',
      '3': '.dzeroth.communities.v1.ListPendingCommunityPostsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'DecideCommunityPost',
      '2': '.dzeroth.communities.v1.DecideCommunityPostRequest',
      '3': '.dzeroth.communities.v1.DecideCommunityPostResponse'
    },
  ],
};

@$core.Deprecated('Use communityServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    CommunityServiceBase$messageJson = {
  '.dzeroth.communities.v1.CreateCommunityRequest': CreateCommunityRequest$json,
  '.dzeroth.communities.v1.CommunityRule': CommunityRule$json,
  '.dzeroth.communities.v1.CreateCommunityResponse':
      CreateCommunityResponse$json,
  '.dzeroth.communities.v1.Community': Community$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.communities.v1.UpdateCommunityRequest': UpdateCommunityRequest$json,
  '.dzeroth.communities.v1.CommunityRuleList': CommunityRuleList$json,
  '.dzeroth.communities.v1.UpdateCommunityResponse':
      UpdateCommunityResponse$json,
  '.dzeroth.communities.v1.GetCommunityRequest': GetCommunityRequest$json,
  '.dzeroth.communities.v1.GetCommunityResponse': GetCommunityResponse$json,
  '.dzeroth.graph.v1.UserListItem': $1.UserListItem$json,
  '.dzeroth.common.v1.AuthorSnapshot': $2.AuthorSnapshot$json,
  '.dzeroth.graph.v1.Relationship': $1.Relationship$json,
  '.dzeroth.communities.v1.ListCommunitiesRequest': ListCommunitiesRequest$json,
  '.dzeroth.communities.v1.ListCommunitiesResponse':
      ListCommunitiesResponse$json,
  '.dzeroth.communities.v1.ListMyCommunitiesRequest':
      ListMyCommunitiesRequest$json,
  '.dzeroth.communities.v1.CommunitySeen': CommunitySeen$json,
  '.dzeroth.communities.v1.ListMyCommunitiesResponse':
      ListMyCommunitiesResponse$json,
  '.dzeroth.communities.v1.JoinCommunityRequest': JoinCommunityRequest$json,
  '.dzeroth.communities.v1.JoinCommunityResponse': JoinCommunityResponse$json,
  '.dzeroth.communities.v1.LeaveCommunityRequest': LeaveCommunityRequest$json,
  '.dzeroth.communities.v1.LeaveCommunityResponse': LeaveCommunityResponse$json,
  '.dzeroth.communities.v1.ListCommunityMembersRequest':
      ListCommunityMembersRequest$json,
  '.dzeroth.communities.v1.ListCommunityMembersResponse':
      ListCommunityMembersResponse$json,
  '.dzeroth.communities.v1.CommunityMember': CommunityMember$json,
  '.dzeroth.communities.v1.SearchCommunityMembersRequest':
      SearchCommunityMembersRequest$json,
  '.dzeroth.communities.v1.SearchCommunityMembersResponse':
      SearchCommunityMembersResponse$json,
  '.dzeroth.communities.v1.HideCommunityPostRequest':
      HideCommunityPostRequest$json,
  '.dzeroth.communities.v1.HideCommunityPostResponse':
      HideCommunityPostResponse$json,
  '.dzeroth.communities.v1.RestoreCommunityPostRequest':
      RestoreCommunityPostRequest$json,
  '.dzeroth.communities.v1.RestoreCommunityPostResponse':
      RestoreCommunityPostResponse$json,
  '.dzeroth.communities.v1.SetMemberRoleRequest': SetMemberRoleRequest$json,
  '.dzeroth.communities.v1.SetMemberRoleResponse': SetMemberRoleResponse$json,
  '.dzeroth.communities.v1.ListModerationLogRequest':
      ListModerationLogRequest$json,
  '.dzeroth.communities.v1.ListModerationLogResponse':
      ListModerationLogResponse$json,
  '.dzeroth.communities.v1.ModerationLogEntry': ModerationLogEntry$json,
  '.dzeroth.communities.v1.ListHiddenCommunityPostsRequest':
      ListHiddenCommunityPostsRequest$json,
  '.dzeroth.communities.v1.ListHiddenCommunityPostsResponse':
      ListHiddenCommunityPostsResponse$json,
  '.dzeroth.communities.v1.HiddenCommunityPost': HiddenCommunityPost$json,
  '.dzeroth.communities.v1.SetCommunityPinRequest': SetCommunityPinRequest$json,
  '.dzeroth.communities.v1.SetCommunityPinResponse':
      SetCommunityPinResponse$json,
  '.dzeroth.communities.v1.ListPendingCommunityPostsRequest':
      ListPendingCommunityPostsRequest$json,
  '.dzeroth.communities.v1.ListPendingCommunityPostsResponse':
      ListPendingCommunityPostsResponse$json,
  '.dzeroth.communities.v1.PendingCommunityPost': PendingCommunityPost$json,
  '.dzeroth.communities.v1.DecideCommunityPostRequest':
      DecideCommunityPostRequest$json,
  '.dzeroth.communities.v1.DecideCommunityPostResponse':
      DecideCommunityPostResponse$json,
};

/// Descriptor for `CommunityService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List communityServiceDescriptor = $convert.base64Decode(
    'ChBDb21tdW5pdHlTZXJ2aWNlEnIKD0NyZWF0ZUNvbW11bml0eRIuLmR6ZXJvdGguY29tbXVuaX'
    'RpZXMudjEuQ3JlYXRlQ29tbXVuaXR5UmVxdWVzdBovLmR6ZXJvdGguY29tbXVuaXRpZXMudjEu'
    'Q3JlYXRlQ29tbXVuaXR5UmVzcG9uc2UScgoPVXBkYXRlQ29tbXVuaXR5Ei4uZHplcm90aC5jb2'
    '1tdW5pdGllcy52MS5VcGRhdGVDb21tdW5pdHlSZXF1ZXN0Gi8uZHplcm90aC5jb21tdW5pdGll'
    'cy52MS5VcGRhdGVDb21tdW5pdHlSZXNwb25zZRJuCgxHZXRDb21tdW5pdHkSKy5kemVyb3RoLm'
    'NvbW11bml0aWVzLnYxLkdldENvbW11bml0eVJlcXVlc3QaLC5kemVyb3RoLmNvbW11bml0aWVz'
    'LnYxLkdldENvbW11bml0eVJlc3BvbnNlIgOQAgESdwoPTGlzdENvbW11bml0aWVzEi4uZHplcm'
    '90aC5jb21tdW5pdGllcy52MS5MaXN0Q29tbXVuaXRpZXNSZXF1ZXN0Gi8uZHplcm90aC5jb21t'
    'dW5pdGllcy52MS5MaXN0Q29tbXVuaXRpZXNSZXNwb25zZSIDkAIBEn0KEUxpc3RNeUNvbW11bm'
    'l0aWVzEjAuZHplcm90aC5jb21tdW5pdGllcy52MS5MaXN0TXlDb21tdW5pdGllc1JlcXVlc3Qa'
    'MS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkxpc3RNeUNvbW11bml0aWVzUmVzcG9uc2UiA5ACAR'
    'JsCg1Kb2luQ29tbXVuaXR5EiwuZHplcm90aC5jb21tdW5pdGllcy52MS5Kb2luQ29tbXVuaXR5'
    'UmVxdWVzdBotLmR6ZXJvdGguY29tbXVuaXRpZXMudjEuSm9pbkNvbW11bml0eVJlc3BvbnNlEm'
    '8KDkxlYXZlQ29tbXVuaXR5Ei0uZHplcm90aC5jb21tdW5pdGllcy52MS5MZWF2ZUNvbW11bml0'
    'eVJlcXVlc3QaLi5kemVyb3RoLmNvbW11bml0aWVzLnYxLkxlYXZlQ29tbXVuaXR5UmVzcG9uc2'
    'UShgEKFExpc3RDb21tdW5pdHlNZW1iZXJzEjMuZHplcm90aC5jb21tdW5pdGllcy52MS5MaXN0'
    'Q29tbXVuaXR5TWVtYmVyc1JlcXVlc3QaNC5kemVyb3RoLmNvbW11bml0aWVzLnYxLkxpc3RDb2'
    '1tdW5pdHlNZW1iZXJzUmVzcG9uc2UiA5ACARKMAQoWU2VhcmNoQ29tbXVuaXR5TWVtYmVycxI1'
    'LmR6ZXJvdGguY29tbXVuaXRpZXMudjEuU2VhcmNoQ29tbXVuaXR5TWVtYmVyc1JlcXVlc3QaNi'
    '5kemVyb3RoLmNvbW11bml0aWVzLnYxLlNlYXJjaENvbW11bml0eU1lbWJlcnNSZXNwb25zZSID'
    'kAIBEngKEUhpZGVDb21tdW5pdHlQb3N0EjAuZHplcm90aC5jb21tdW5pdGllcy52MS5IaWRlQ2'
    '9tbXVuaXR5UG9zdFJlcXVlc3QaMS5kemVyb3RoLmNvbW11bml0aWVzLnYxLkhpZGVDb21tdW5p'
    'dHlQb3N0UmVzcG9uc2USgQEKFFJlc3RvcmVDb21tdW5pdHlQb3N0EjMuZHplcm90aC5jb21tdW'
    '5pdGllcy52MS5SZXN0b3JlQ29tbXVuaXR5UG9zdFJlcXVlc3QaNC5kemVyb3RoLmNvbW11bml0'
    'aWVzLnYxLlJlc3RvcmVDb21tdW5pdHlQb3N0UmVzcG9uc2USbAoNU2V0TWVtYmVyUm9sZRIsLm'
    'R6ZXJvdGguY29tbXVuaXRpZXMudjEuU2V0TWVtYmVyUm9sZVJlcXVlc3QaLS5kemVyb3RoLmNv'
    'bW11bml0aWVzLnYxLlNldE1lbWJlclJvbGVSZXNwb25zZRJ9ChFMaXN0TW9kZXJhdGlvbkxvZx'
    'IwLmR6ZXJvdGguY29tbXVuaXRpZXMudjEuTGlzdE1vZGVyYXRpb25Mb2dSZXF1ZXN0GjEuZHpl'
    'cm90aC5jb21tdW5pdGllcy52MS5MaXN0TW9kZXJhdGlvbkxvZ1Jlc3BvbnNlIgOQAgESkgEKGE'
    'xpc3RIaWRkZW5Db21tdW5pdHlQb3N0cxI3LmR6ZXJvdGguY29tbXVuaXRpZXMudjEuTGlzdEhp'
    'ZGRlbkNvbW11bml0eVBvc3RzUmVxdWVzdBo4LmR6ZXJvdGguY29tbXVuaXRpZXMudjEuTGlzdE'
    'hpZGRlbkNvbW11bml0eVBvc3RzUmVzcG9uc2UiA5ACARJyCg9TZXRDb21tdW5pdHlQaW4SLi5k'
    'emVyb3RoLmNvbW11bml0aWVzLnYxLlNldENvbW11bml0eVBpblJlcXVlc3QaLy5kemVyb3RoLm'
    'NvbW11bml0aWVzLnYxLlNldENvbW11bml0eVBpblJlc3BvbnNlEpUBChlMaXN0UGVuZGluZ0Nv'
    'bW11bml0eVBvc3RzEjguZHplcm90aC5jb21tdW5pdGllcy52MS5MaXN0UGVuZGluZ0NvbW11bm'
    'l0eVBvc3RzUmVxdWVzdBo5LmR6ZXJvdGguY29tbXVuaXRpZXMudjEuTGlzdFBlbmRpbmdDb21t'
    'dW5pdHlQb3N0c1Jlc3BvbnNlIgOQAgESfgoTRGVjaWRlQ29tbXVuaXR5UG9zdBIyLmR6ZXJvdG'
    'guY29tbXVuaXRpZXMudjEuRGVjaWRlQ29tbXVuaXR5UG9zdFJlcXVlc3QaMy5kemVyb3RoLmNv'
    'bW11bml0aWVzLnYxLkRlY2lkZUNvbW11bml0eVBvc3RSZXNwb25zZQ==');
