// This is a generated file - do not edit.
//
// Generated from dzeroth/graph/v1/graph.proto.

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

@$core.Deprecated('Use followStateDescriptor instead')
const FollowState$json = {
  '1': 'FollowState',
  '2': [
    {'1': 'FOLLOW_STATE_UNSPECIFIED', '2': 0},
    {'1': 'FOLLOW_STATE_NONE', '2': 1},
    {'1': 'FOLLOW_STATE_FOLLOWING', '2': 2},
    {'1': 'FOLLOW_STATE_REQUESTED', '2': 3},
  ],
};

/// Descriptor for `FollowState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List followStateDescriptor = $convert.base64Decode(
    'CgtGb2xsb3dTdGF0ZRIcChhGT0xMT1dfU1RBVEVfVU5TUEVDSUZJRUQQABIVChFGT0xMT1dfU1'
    'RBVEVfTk9ORRABEhoKFkZPTExPV19TVEFURV9GT0xMT1dJTkcQAhIaChZGT0xMT1dfU1RBVEVf'
    'UkVRVUVTVEVEEAM=');

@$core.Deprecated('Use relationshipDescriptor instead')
const Relationship$json = {
  '1': 'Relationship',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {
      '1': 'follow_state',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.graph.v1.FollowState',
      '10': 'followState'
    },
    {'1': 'blocking', '3': 3, '4': 1, '5': 8, '10': 'blocking'},
    {'1': 'muting', '3': 4, '4': 1, '5': 8, '10': 'muting'},
  ],
};

/// Descriptor for `Relationship`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List relationshipDescriptor = $convert.base64Decode(
    'CgxSZWxhdGlvbnNoaXASHQoHdXNlcl9pZBgBIAEoCUIE6OAYAVIGdXNlcklkEkAKDGZvbGxvd1'
    '9zdGF0ZRgCIAEoDjIdLmR6ZXJvdGguZ3JhcGgudjEuRm9sbG93U3RhdGVSC2ZvbGxvd1N0YXRl'
    'EhoKCGJsb2NraW5nGAMgASgIUghibG9ja2luZxIWCgZtdXRpbmcYBCABKAhSBm11dGluZw==');

@$core.Deprecated('Use userListItemDescriptor instead')
const UserListItem$json = {
  '1': 'UserListItem',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'user'
    },
    {
      '1': 'since',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'since'
    },
    {
      '1': 'relationship',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
    {'1': 'bio', '3': 4, '4': 1, '5': 9, '10': 'bio'},
    {'1': 'unavailable', '3': 5, '4': 1, '5': 8, '10': 'unavailable'},
  ],
};

/// Descriptor for `UserListItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List userListItemDescriptor = $convert.base64Decode(
    'CgxVc2VyTGlzdEl0ZW0SNQoEdXNlchgBIAEoCzIhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvcl'
    'NuYXBzaG90UgR1c2VyEjAKBXNpbmNlGAIgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFt'
    'cFIFc2luY2USQgoMcmVsYXRpb25zaGlwGAMgASgLMh4uZHplcm90aC5ncmFwaC52MS5SZWxhdG'
    'lvbnNoaXBSDHJlbGF0aW9uc2hpcBIQCgNiaW8YBCABKAlSA2JpbxIgCgt1bmF2YWlsYWJsZRgF'
    'IAEoCFILdW5hdmFpbGFibGU=');

@$core.Deprecated('Use followRequestDescriptor instead')
const FollowRequest$json = {
  '1': 'FollowRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `FollowRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List followRequestDescriptor = $convert.base64Decode(
    'Cg1Gb2xsb3dSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbXBvdGVuY3lLZX'
    'kSHQoHdXNlcl9pZBgCIAEoCUIE6OAYAVIGdXNlcklk');

@$core.Deprecated('Use followResponseDescriptor instead')
const FollowResponse$json = {
  '1': 'FollowResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `FollowResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List followResponseDescriptor = $convert.base64Decode(
    'Cg5Gb2xsb3dSZXNwb25zZRJCCgxyZWxhdGlvbnNoaXAYASABKAsyHi5kemVyb3RoLmdyYXBoLn'
    'YxLlJlbGF0aW9uc2hpcFIMcmVsYXRpb25zaGlw');

@$core.Deprecated('Use unfollowRequestDescriptor instead')
const UnfollowRequest$json = {
  '1': 'UnfollowRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `UnfollowRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unfollowRequestDescriptor = $convert.base64Decode(
    'Cg9VbmZvbGxvd1JlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW5jeU'
    'tleRIdCgd1c2VyX2lkGAIgASgJQgTo4BgBUgZ1c2VySWQ=');

@$core.Deprecated('Use unfollowResponseDescriptor instead')
const UnfollowResponse$json = {
  '1': 'UnfollowResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `UnfollowResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unfollowResponseDescriptor = $convert.base64Decode(
    'ChBVbmZvbGxvd1Jlc3BvbnNlEkIKDHJlbGF0aW9uc2hpcBgBIAEoCzIeLmR6ZXJvdGguZ3JhcG'
    'gudjEuUmVsYXRpb25zaGlwUgxyZWxhdGlvbnNoaXA=');

@$core.Deprecated('Use listFollowRequestsRequestDescriptor instead')
const ListFollowRequestsRequest$json = {
  '1': 'ListFollowRequestsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListFollowRequestsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowRequestsRequestDescriptor =
    $convert.base64Decode(
        'ChlMaXN0Rm9sbG93UmVxdWVzdHNSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZVNpem'
        'USHQoKcGFnZV90b2tlbhgCIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use listFollowRequestsResponseDescriptor instead')
const ListFollowRequestsResponse$json = {
  '1': 'ListFollowRequestsResponse',
  '2': [
    {
      '1': 'requests',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'requests'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListFollowRequestsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowRequestsResponseDescriptor =
    $convert.base64Decode(
        'ChpMaXN0Rm9sbG93UmVxdWVzdHNSZXNwb25zZRI6CghyZXF1ZXN0cxgBIAMoCzIeLmR6ZXJvdG'
        'guZ3JhcGgudjEuVXNlckxpc3RJdGVtUghyZXF1ZXN0cxImCg9uZXh0X3BhZ2VfdG9rZW4YAiAB'
        'KAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use respondToFollowRequestRequestDescriptor instead')
const RespondToFollowRequestRequest$json = {
  '1': 'RespondToFollowRequestRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'requester_user_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'requesterUserId'
    },
    {'1': 'accept', '3': 3, '4': 1, '5': 8, '10': 'accept'},
  ],
};

/// Descriptor for `RespondToFollowRequestRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List respondToFollowRequestRequestDescriptor =
    $convert.base64Decode(
        'Ch1SZXNwb25kVG9Gb2xsb3dSZXF1ZXN0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKA'
        'lSDmlkZW1wb3RlbmN5S2V5EjAKEXJlcXVlc3Rlcl91c2VyX2lkGAIgASgJQgTo4BgBUg9yZXF1'
        'ZXN0ZXJVc2VySWQSFgoGYWNjZXB0GAMgASgIUgZhY2NlcHQ=');

@$core.Deprecated('Use respondToFollowRequestResponseDescriptor instead')
const RespondToFollowRequestResponse$json = {
  '1': 'RespondToFollowRequestResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `RespondToFollowRequestResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List respondToFollowRequestResponseDescriptor =
    $convert.base64Decode(
        'Ch5SZXNwb25kVG9Gb2xsb3dSZXF1ZXN0UmVzcG9uc2USQgoMcmVsYXRpb25zaGlwGAEgASgLMh'
        '4uZHplcm90aC5ncmFwaC52MS5SZWxhdGlvbnNoaXBSDHJlbGF0aW9uc2hpcA==');

@$core.Deprecated('Use blockRequestDescriptor instead')
const BlockRequest$json = {
  '1': 'BlockRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `BlockRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List blockRequestDescriptor = $convert.base64Decode(
    'CgxCbG9ja1JlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW5jeUtleR'
    'IdCgd1c2VyX2lkGAIgASgJQgTo4BgBUgZ1c2VySWQ=');

@$core.Deprecated('Use blockResponseDescriptor instead')
const BlockResponse$json = {
  '1': 'BlockResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `BlockResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List blockResponseDescriptor = $convert.base64Decode(
    'Cg1CbG9ja1Jlc3BvbnNlEkIKDHJlbGF0aW9uc2hpcBgBIAEoCzIeLmR6ZXJvdGguZ3JhcGgudj'
    'EuUmVsYXRpb25zaGlwUgxyZWxhdGlvbnNoaXA=');

@$core.Deprecated('Use unblockRequestDescriptor instead')
const UnblockRequest$json = {
  '1': 'UnblockRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `UnblockRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unblockRequestDescriptor = $convert.base64Decode(
    'Cg5VbmJsb2NrUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3RlbmN5S2'
    'V5Eh0KB3VzZXJfaWQYAiABKAlCBOjgGAFSBnVzZXJJZA==');

@$core.Deprecated('Use unblockResponseDescriptor instead')
const UnblockResponse$json = {
  '1': 'UnblockResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `UnblockResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unblockResponseDescriptor = $convert.base64Decode(
    'Cg9VbmJsb2NrUmVzcG9uc2USQgoMcmVsYXRpb25zaGlwGAEgASgLMh4uZHplcm90aC5ncmFwaC'
    '52MS5SZWxhdGlvbnNoaXBSDHJlbGF0aW9uc2hpcA==');

@$core.Deprecated('Use muteRequestDescriptor instead')
const MuteRequest$json = {
  '1': 'MuteRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `MuteRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List muteRequestDescriptor = $convert.base64Decode(
    'CgtNdXRlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3RlbmN5S2V5Eh'
    '0KB3VzZXJfaWQYAiABKAlCBOjgGAFSBnVzZXJJZA==');

@$core.Deprecated('Use muteResponseDescriptor instead')
const MuteResponse$json = {
  '1': 'MuteResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `MuteResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List muteResponseDescriptor = $convert.base64Decode(
    'CgxNdXRlUmVzcG9uc2USQgoMcmVsYXRpb25zaGlwGAEgASgLMh4uZHplcm90aC5ncmFwaC52MS'
    '5SZWxhdGlvbnNoaXBSDHJlbGF0aW9uc2hpcA==');

@$core.Deprecated('Use unmuteRequestDescriptor instead')
const UnmuteRequest$json = {
  '1': 'UnmuteRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `UnmuteRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unmuteRequestDescriptor = $convert.base64Decode(
    'Cg1Vbm11dGVSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbXBvdGVuY3lLZX'
    'kSHQoHdXNlcl9pZBgCIAEoCUIE6OAYAVIGdXNlcklk');

@$core.Deprecated('Use unmuteResponseDescriptor instead')
const UnmuteResponse$json = {
  '1': 'UnmuteResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
  ],
};

/// Descriptor for `UnmuteResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unmuteResponseDescriptor = $convert.base64Decode(
    'Cg5Vbm11dGVSZXNwb25zZRJCCgxyZWxhdGlvbnNoaXAYASABKAsyHi5kemVyb3RoLmdyYXBoLn'
    'YxLlJlbGF0aW9uc2hpcFIMcmVsYXRpb25zaGlw');

@$core.Deprecated('Use getRelationshipsRequestDescriptor instead')
const GetRelationshipsRequest$json = {
  '1': 'GetRelationshipsRequest',
  '2': [
    {'1': 'user_ids', '3': 1, '4': 3, '5': 9, '8': {}, '10': 'userIds'},
  ],
};

/// Descriptor for `GetRelationshipsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRelationshipsRequestDescriptor =
    $convert.base64Decode(
        'ChdHZXRSZWxhdGlvbnNoaXBzUmVxdWVzdBIfCgh1c2VyX2lkcxgBIAMoCUIE6OAYAVIHdXNlck'
        'lkcw==');

@$core.Deprecated('Use getRelationshipsResponseDescriptor instead')
const GetRelationshipsResponse$json = {
  '1': 'GetRelationshipsResponse',
  '2': [
    {
      '1': 'relationships',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationships'
    },
  ],
};

/// Descriptor for `GetRelationshipsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRelationshipsResponseDescriptor =
    $convert.base64Decode(
        'ChhHZXRSZWxhdGlvbnNoaXBzUmVzcG9uc2USRAoNcmVsYXRpb25zaGlwcxgBIAMoCzIeLmR6ZX'
        'JvdGguZ3JhcGgudjEuUmVsYXRpb25zaGlwUg1yZWxhdGlvbnNoaXBz');

@$core.Deprecated('Use getProfileRelationshipRequestDescriptor instead')
const GetProfileRelationshipRequest$json = {
  '1': 'GetProfileRelationshipRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `GetProfileRelationshipRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getProfileRelationshipRequestDescriptor =
    $convert.base64Decode(
        'Ch1HZXRQcm9maWxlUmVsYXRpb25zaGlwUmVxdWVzdBIdCgd1c2VyX2lkGAEgASgJQgTo4BgBUg'
        'Z1c2VySWQ=');

@$core.Deprecated('Use getProfileRelationshipResponseDescriptor instead')
const GetProfileRelationshipResponse$json = {
  '1': 'GetProfileRelationshipResponse',
  '2': [
    {
      '1': 'relationship',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.Relationship',
      '10': 'relationship'
    },
    {'1': 'followed_by', '3': 2, '4': 1, '5': 8, '10': 'followedBy'},
  ],
};

/// Descriptor for `GetProfileRelationshipResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getProfileRelationshipResponseDescriptor =
    $convert.base64Decode(
        'Ch5HZXRQcm9maWxlUmVsYXRpb25zaGlwUmVzcG9uc2USQgoMcmVsYXRpb25zaGlwGAEgASgLMh'
        '4uZHplcm90aC5ncmFwaC52MS5SZWxhdGlvbnNoaXBSDHJlbGF0aW9uc2hpcBIfCgtmb2xsb3dl'
        'ZF9ieRgCIAEoCFIKZm9sbG93ZWRCeQ==');

@$core.Deprecated('Use listSuggestedUsersRequestDescriptor instead')
const ListSuggestedUsersRequest$json = {
  '1': 'ListSuggestedUsersRequest',
  '2': [
    {'1': 'max_results', '3': 1, '4': 1, '5': 5, '10': 'maxResults'},
  ],
};

/// Descriptor for `ListSuggestedUsersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSuggestedUsersRequestDescriptor =
    $convert.base64Decode(
        'ChlMaXN0U3VnZ2VzdGVkVXNlcnNSZXF1ZXN0Eh8KC21heF9yZXN1bHRzGAEgASgFUgptYXhSZX'
        'N1bHRz');

@$core.Deprecated('Use listSuggestedUsersResponseDescriptor instead')
const ListSuggestedUsersResponse$json = {
  '1': 'ListSuggestedUsersResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
  ],
};

/// Descriptor for `ListSuggestedUsersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSuggestedUsersResponseDescriptor =
    $convert.base64Decode(
        'ChpMaXN0U3VnZ2VzdGVkVXNlcnNSZXNwb25zZRI0CgV1c2VycxgBIAMoCzIeLmR6ZXJvdGguZ3'
        'JhcGgudjEuVXNlckxpc3RJdGVtUgV1c2Vycw==');

@$core.Deprecated('Use listFollowersRequestDescriptor instead')
const ListFollowersRequest$json = {
  '1': 'ListFollowersRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListFollowersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowersRequestDescriptor = $convert.base64Decode(
    'ChRMaXN0Rm9sbG93ZXJzUmVxdWVzdBIdCgd1c2VyX2lkGAEgASgJQgTo4BgBUgZ1c2VySWQSGw'
    'oJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9r'
    'ZW4=');

@$core.Deprecated('Use listFollowersResponseDescriptor instead')
const ListFollowersResponse$json = {
  '1': 'ListFollowersResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListFollowersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowersResponseDescriptor = $convert.base64Decode(
    'ChVMaXN0Rm9sbG93ZXJzUmVzcG9uc2USNAoFdXNlcnMYASADKAsyHi5kemVyb3RoLmdyYXBoLn'
    'YxLlVzZXJMaXN0SXRlbVIFdXNlcnMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFn'
    'ZVRva2Vu');

@$core.Deprecated('Use listFollowingRequestDescriptor instead')
const ListFollowingRequest$json = {
  '1': 'ListFollowingRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListFollowingRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowingRequestDescriptor = $convert.base64Decode(
    'ChRMaXN0Rm9sbG93aW5nUmVxdWVzdBIdCgd1c2VyX2lkGAEgASgJQgTo4BgBUgZ1c2VySWQSGw'
    'oJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9r'
    'ZW4=');

@$core.Deprecated('Use listFollowingResponseDescriptor instead')
const ListFollowingResponse$json = {
  '1': 'ListFollowingResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListFollowingResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowingResponseDescriptor = $convert.base64Decode(
    'ChVMaXN0Rm9sbG93aW5nUmVzcG9uc2USNAoFdXNlcnMYASADKAsyHi5kemVyb3RoLmdyYXBoLn'
    'YxLlVzZXJMaXN0SXRlbVIFdXNlcnMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFn'
    'ZVRva2Vu');

@$core.Deprecated('Use listMutualsRequestDescriptor instead')
const ListMutualsRequest$json = {
  '1': 'ListMutualsRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListMutualsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMutualsRequestDescriptor = $convert.base64Decode(
    'ChJMaXN0TXV0dWFsc1JlcXVlc3QSHQoHdXNlcl9pZBgBIAEoCUIE6OAYAVIGdXNlcklkEhsKCX'
    'BhZ2Vfc2l6ZRgCIAEoBVIIcGFnZVNpemUSHQoKcGFnZV90b2tlbhgDIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use listMutualsResponseDescriptor instead')
const ListMutualsResponse$json = {
  '1': 'ListMutualsResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListMutualsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMutualsResponseDescriptor = $convert.base64Decode(
    'ChNMaXN0TXV0dWFsc1Jlc3BvbnNlEjQKBXVzZXJzGAEgAygLMh4uZHplcm90aC5ncmFwaC52MS'
    '5Vc2VyTGlzdEl0ZW1SBXVzZXJzEiYKD25leHRfcGFnZV90b2tlbhgCIAEoCVINbmV4dFBhZ2VU'
    'b2tlbg==');

@$core.Deprecated('Use listBlockedUsersRequestDescriptor instead')
const ListBlockedUsersRequest$json = {
  '1': 'ListBlockedUsersRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListBlockedUsersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listBlockedUsersRequestDescriptor =
    $convert.base64Decode(
        'ChdMaXN0QmxvY2tlZFVzZXJzUmVxdWVzdBIbCglwYWdlX3NpemUYASABKAVSCHBhZ2VTaXplEh'
        '0KCnBhZ2VfdG9rZW4YAiABKAlSCXBhZ2VUb2tlbg==');

@$core.Deprecated('Use listBlockedUsersResponseDescriptor instead')
const ListBlockedUsersResponse$json = {
  '1': 'ListBlockedUsersResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListBlockedUsersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listBlockedUsersResponseDescriptor = $convert.base64Decode(
    'ChhMaXN0QmxvY2tlZFVzZXJzUmVzcG9uc2USNAoFdXNlcnMYASADKAsyHi5kemVyb3RoLmdyYX'
    'BoLnYxLlVzZXJMaXN0SXRlbVIFdXNlcnMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0'
    'UGFnZVRva2Vu');

@$core.Deprecated('Use listMutedUsersRequestDescriptor instead')
const ListMutedUsersRequest$json = {
  '1': 'ListMutedUsersRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListMutedUsersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMutedUsersRequestDescriptor = $convert.base64Decode(
    'ChVMaXN0TXV0ZWRVc2Vyc1JlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZRIdCg'
    'pwYWdlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use listMutedUsersResponseDescriptor instead')
const ListMutedUsersResponse$json = {
  '1': 'ListMutedUsersResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListMutedUsersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMutedUsersResponseDescriptor = $convert.base64Decode(
    'ChZMaXN0TXV0ZWRVc2Vyc1Jlc3BvbnNlEjQKBXVzZXJzGAEgAygLMh4uZHplcm90aC5ncmFwaC'
    '52MS5Vc2VyTGlzdEl0ZW1SBXVzZXJzEiYKD25leHRfcGFnZV90b2tlbhgCIAEoCVINbmV4dFBh'
    'Z2VUb2tlbg==');

@$core.Deprecated('Use listCommonGroundRequestDescriptor instead')
const ListCommonGroundRequest$json = {
  '1': 'ListCommonGroundRequest',
  '2': [
    {'1': 'user_ids', '3': 1, '4': 3, '5': 9, '8': {}, '10': 'userIds'},
    {'1': 'include_hosting', '3': 2, '4': 1, '5': 8, '10': 'includeHosting'},
  ],
};

/// Descriptor for `ListCommonGroundRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommonGroundRequestDescriptor =
    $convert.base64Decode(
        'ChdMaXN0Q29tbW9uR3JvdW5kUmVxdWVzdBIfCgh1c2VyX2lkcxgBIAMoCUIE6OAYAVIHdXNlck'
        'lkcxInCg9pbmNsdWRlX2hvc3RpbmcYAiABKAhSDmluY2x1ZGVIb3N0aW5n');

@$core.Deprecated('Use listCommonGroundResponseDescriptor instead')
const ListCommonGroundResponse$json = {
  '1': 'ListCommonGroundResponse',
  '2': [
    {
      '1': 'people',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.CommonGround',
      '10': 'people'
    },
  ],
};

/// Descriptor for `ListCommonGroundResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCommonGroundResponseDescriptor =
    $convert.base64Decode(
        'ChhMaXN0Q29tbW9uR3JvdW5kUmVzcG9uc2USNgoGcGVvcGxlGAEgAygLMh4uZHplcm90aC5ncm'
        'FwaC52MS5Db21tb25Hcm91bmRSBnBlb3BsZQ==');

@$core.Deprecated('Use commonGroundDescriptor instead')
const CommonGround$json = {
  '1': 'CommonGround',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {
      '1': 'plan',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.CommonPlan',
      '10': 'plan'
    },
    {
      '1': 'community',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.CommonCommunity',
      '10': 'community'
    },
    {
      '1': 'followed_by',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'followedBy'
    },
    {'1': 'followed_by_count', '3': 5, '4': 1, '5': 5, '10': 'followedByCount'},
    {
      '1': 'hosting',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.graph.v1.CommonPlan',
      '10': 'hosting'
    },
  ],
};

/// Descriptor for `CommonGround`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commonGroundDescriptor = $convert.base64Decode(
    'CgxDb21tb25Hcm91bmQSHQoHdXNlcl9pZBgBIAEoCUIE6OAYAVIGdXNlcklkEjAKBHBsYW4YAi'
    'ABKAsyHC5kemVyb3RoLmdyYXBoLnYxLkNvbW1vblBsYW5SBHBsYW4SPwoJY29tbXVuaXR5GAMg'
    'ASgLMiEuZHplcm90aC5ncmFwaC52MS5Db21tb25Db21tdW5pdHlSCWNvbW11bml0eRJCCgtmb2'
    'xsb3dlZF9ieRgEIAMoCzIhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvclNuYXBzaG90Ugpmb2xs'
    'b3dlZEJ5EioKEWZvbGxvd2VkX2J5X2NvdW50GAUgASgFUg9mb2xsb3dlZEJ5Q291bnQSNgoHaG'
    '9zdGluZxgGIAEoCzIcLmR6ZXJvdGguZ3JhcGgudjEuQ29tbW9uUGxhblIHaG9zdGluZw==');

@$core.Deprecated('Use commonPlanDescriptor instead')
const CommonPlan$json = {
  '1': 'CommonPlan',
  '2': [
    {'1': 'beacon_id', '3': 1, '4': 1, '5': 9, '10': 'beaconId'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'start_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'startAt'
    },
    {'1': 'asked', '3': 4, '4': 1, '5': 8, '10': 'asked'},
  ],
};

/// Descriptor for `CommonPlan`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commonPlanDescriptor = $convert.base64Decode(
    'CgpDb21tb25QbGFuEhsKCWJlYWNvbl9pZBgBIAEoCVIIYmVhY29uSWQSFAoFdGl0bGUYAiABKA'
    'lSBXRpdGxlEjUKCHN0YXJ0X2F0GAMgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIH'
    'c3RhcnRBdBIUCgVhc2tlZBgEIAEoCFIFYXNrZWQ=');

@$core.Deprecated('Use commonCommunityDescriptor instead')
const CommonCommunity$json = {
  '1': 'CommonCommunity',
  '2': [
    {'1': 'community_id', '3': 1, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `CommonCommunity`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commonCommunityDescriptor = $convert.base64Decode(
    'Cg9Db21tb25Db21tdW5pdHkSIQoMY29tbXVuaXR5X2lkGAEgASgJUgtjb21tdW5pdHlJZBISCg'
    'RuYW1lGAIgASgJUgRuYW1l');

@$core.Deprecated('Use listSimilarUsersRequestDescriptor instead')
const ListSimilarUsersRequest$json = {
  '1': 'ListSimilarUsersRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'max_results', '3': 2, '4': 1, '5': 5, '10': 'maxResults'},
  ],
};

/// Descriptor for `ListSimilarUsersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSimilarUsersRequestDescriptor =
    $convert.base64Decode(
        'ChdMaXN0U2ltaWxhclVzZXJzUmVxdWVzdBIdCgd1c2VyX2lkGAEgASgJQgTo4BgBUgZ1c2VySW'
        'QSHwoLbWF4X3Jlc3VsdHMYAiABKAVSCm1heFJlc3VsdHM=');

@$core.Deprecated('Use listSimilarUsersResponseDescriptor instead')
const ListSimilarUsersResponse$json = {
  '1': 'ListSimilarUsersResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
  ],
};

/// Descriptor for `ListSimilarUsersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSimilarUsersResponseDescriptor =
    $convert.base64Decode(
        'ChhMaXN0U2ltaWxhclVzZXJzUmVzcG9uc2USNAoFdXNlcnMYASADKAsyHi5kemVyb3RoLmdyYX'
        'BoLnYxLlVzZXJMaXN0SXRlbVIFdXNlcnM=');

@$core.Deprecated('Use searchFollowingRequestDescriptor instead')
const SearchFollowingRequest$json = {
  '1': 'SearchFollowingRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'limit', '3': 2, '4': 1, '5': 5, '10': 'limit'},
  ],
};

/// Descriptor for `SearchFollowingRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchFollowingRequestDescriptor =
    $convert.base64Decode(
        'ChZTZWFyY2hGb2xsb3dpbmdSZXF1ZXN0EhQKBXF1ZXJ5GAEgASgJUgVxdWVyeRIUCgVsaW1pdB'
        'gCIAEoBVIFbGltaXQ=');

@$core.Deprecated('Use searchFollowingResponseDescriptor instead')
const SearchFollowingResponse$json = {
  '1': 'SearchFollowingResponse',
  '2': [
    {
      '1': 'users',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.graph.v1.UserListItem',
      '10': 'users'
    },
  ],
};

/// Descriptor for `SearchFollowingResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchFollowingResponseDescriptor =
    $convert.base64Decode(
        'ChdTZWFyY2hGb2xsb3dpbmdSZXNwb25zZRI0CgV1c2VycxgBIAMoCzIeLmR6ZXJvdGguZ3JhcG'
        'gudjEuVXNlckxpc3RJdGVtUgV1c2Vycw==');

const $core.Map<$core.String, $core.dynamic> GraphServiceBase$json = {
  '1': 'GraphService',
  '2': [
    {
      '1': 'Follow',
      '2': '.dzeroth.graph.v1.FollowRequest',
      '3': '.dzeroth.graph.v1.FollowResponse'
    },
    {
      '1': 'Unfollow',
      '2': '.dzeroth.graph.v1.UnfollowRequest',
      '3': '.dzeroth.graph.v1.UnfollowResponse'
    },
    {
      '1': 'ListFollowRequests',
      '2': '.dzeroth.graph.v1.ListFollowRequestsRequest',
      '3': '.dzeroth.graph.v1.ListFollowRequestsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'RespondToFollowRequest',
      '2': '.dzeroth.graph.v1.RespondToFollowRequestRequest',
      '3': '.dzeroth.graph.v1.RespondToFollowRequestResponse'
    },
    {
      '1': 'Block',
      '2': '.dzeroth.graph.v1.BlockRequest',
      '3': '.dzeroth.graph.v1.BlockResponse'
    },
    {
      '1': 'Unblock',
      '2': '.dzeroth.graph.v1.UnblockRequest',
      '3': '.dzeroth.graph.v1.UnblockResponse'
    },
    {
      '1': 'Mute',
      '2': '.dzeroth.graph.v1.MuteRequest',
      '3': '.dzeroth.graph.v1.MuteResponse'
    },
    {
      '1': 'Unmute',
      '2': '.dzeroth.graph.v1.UnmuteRequest',
      '3': '.dzeroth.graph.v1.UnmuteResponse'
    },
    {
      '1': 'GetRelationships',
      '2': '.dzeroth.graph.v1.GetRelationshipsRequest',
      '3': '.dzeroth.graph.v1.GetRelationshipsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetProfileRelationship',
      '2': '.dzeroth.graph.v1.GetProfileRelationshipRequest',
      '3': '.dzeroth.graph.v1.GetProfileRelationshipResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListSuggestedUsers',
      '2': '.dzeroth.graph.v1.ListSuggestedUsersRequest',
      '3': '.dzeroth.graph.v1.ListSuggestedUsersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListFollowers',
      '2': '.dzeroth.graph.v1.ListFollowersRequest',
      '3': '.dzeroth.graph.v1.ListFollowersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListFollowing',
      '2': '.dzeroth.graph.v1.ListFollowingRequest',
      '3': '.dzeroth.graph.v1.ListFollowingResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListMutuals',
      '2': '.dzeroth.graph.v1.ListMutualsRequest',
      '3': '.dzeroth.graph.v1.ListMutualsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListSimilarUsers',
      '2': '.dzeroth.graph.v1.ListSimilarUsersRequest',
      '3': '.dzeroth.graph.v1.ListSimilarUsersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchFollowing',
      '2': '.dzeroth.graph.v1.SearchFollowingRequest',
      '3': '.dzeroth.graph.v1.SearchFollowingResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListCommonGround',
      '2': '.dzeroth.graph.v1.ListCommonGroundRequest',
      '3': '.dzeroth.graph.v1.ListCommonGroundResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListBlockedUsers',
      '2': '.dzeroth.graph.v1.ListBlockedUsersRequest',
      '3': '.dzeroth.graph.v1.ListBlockedUsersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListMutedUsers',
      '2': '.dzeroth.graph.v1.ListMutedUsersRequest',
      '3': '.dzeroth.graph.v1.ListMutedUsersResponse',
      '4': {'34': 1},
    },
  ],
};

@$core.Deprecated('Use graphServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    GraphServiceBase$messageJson = {
  '.dzeroth.graph.v1.FollowRequest': FollowRequest$json,
  '.dzeroth.graph.v1.FollowResponse': FollowResponse$json,
  '.dzeroth.graph.v1.Relationship': Relationship$json,
  '.dzeroth.graph.v1.UnfollowRequest': UnfollowRequest$json,
  '.dzeroth.graph.v1.UnfollowResponse': UnfollowResponse$json,
  '.dzeroth.graph.v1.ListFollowRequestsRequest': ListFollowRequestsRequest$json,
  '.dzeroth.graph.v1.ListFollowRequestsResponse':
      ListFollowRequestsResponse$json,
  '.dzeroth.graph.v1.UserListItem': UserListItem$json,
  '.dzeroth.common.v1.AuthorSnapshot': $0.AuthorSnapshot$json,
  '.google.protobuf.Timestamp': $1.Timestamp$json,
  '.dzeroth.graph.v1.RespondToFollowRequestRequest':
      RespondToFollowRequestRequest$json,
  '.dzeroth.graph.v1.RespondToFollowRequestResponse':
      RespondToFollowRequestResponse$json,
  '.dzeroth.graph.v1.BlockRequest': BlockRequest$json,
  '.dzeroth.graph.v1.BlockResponse': BlockResponse$json,
  '.dzeroth.graph.v1.UnblockRequest': UnblockRequest$json,
  '.dzeroth.graph.v1.UnblockResponse': UnblockResponse$json,
  '.dzeroth.graph.v1.MuteRequest': MuteRequest$json,
  '.dzeroth.graph.v1.MuteResponse': MuteResponse$json,
  '.dzeroth.graph.v1.UnmuteRequest': UnmuteRequest$json,
  '.dzeroth.graph.v1.UnmuteResponse': UnmuteResponse$json,
  '.dzeroth.graph.v1.GetRelationshipsRequest': GetRelationshipsRequest$json,
  '.dzeroth.graph.v1.GetRelationshipsResponse': GetRelationshipsResponse$json,
  '.dzeroth.graph.v1.GetProfileRelationshipRequest':
      GetProfileRelationshipRequest$json,
  '.dzeroth.graph.v1.GetProfileRelationshipResponse':
      GetProfileRelationshipResponse$json,
  '.dzeroth.graph.v1.ListSuggestedUsersRequest': ListSuggestedUsersRequest$json,
  '.dzeroth.graph.v1.ListSuggestedUsersResponse':
      ListSuggestedUsersResponse$json,
  '.dzeroth.graph.v1.ListFollowersRequest': ListFollowersRequest$json,
  '.dzeroth.graph.v1.ListFollowersResponse': ListFollowersResponse$json,
  '.dzeroth.graph.v1.ListFollowingRequest': ListFollowingRequest$json,
  '.dzeroth.graph.v1.ListFollowingResponse': ListFollowingResponse$json,
  '.dzeroth.graph.v1.ListMutualsRequest': ListMutualsRequest$json,
  '.dzeroth.graph.v1.ListMutualsResponse': ListMutualsResponse$json,
  '.dzeroth.graph.v1.ListSimilarUsersRequest': ListSimilarUsersRequest$json,
  '.dzeroth.graph.v1.ListSimilarUsersResponse': ListSimilarUsersResponse$json,
  '.dzeroth.graph.v1.SearchFollowingRequest': SearchFollowingRequest$json,
  '.dzeroth.graph.v1.SearchFollowingResponse': SearchFollowingResponse$json,
  '.dzeroth.graph.v1.ListCommonGroundRequest': ListCommonGroundRequest$json,
  '.dzeroth.graph.v1.ListCommonGroundResponse': ListCommonGroundResponse$json,
  '.dzeroth.graph.v1.CommonGround': CommonGround$json,
  '.dzeroth.graph.v1.CommonPlan': CommonPlan$json,
  '.dzeroth.graph.v1.CommonCommunity': CommonCommunity$json,
  '.dzeroth.graph.v1.ListBlockedUsersRequest': ListBlockedUsersRequest$json,
  '.dzeroth.graph.v1.ListBlockedUsersResponse': ListBlockedUsersResponse$json,
  '.dzeroth.graph.v1.ListMutedUsersRequest': ListMutedUsersRequest$json,
  '.dzeroth.graph.v1.ListMutedUsersResponse': ListMutedUsersResponse$json,
};

/// Descriptor for `GraphService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List graphServiceDescriptor = $convert.base64Decode(
    'CgxHcmFwaFNlcnZpY2USSwoGRm9sbG93Eh8uZHplcm90aC5ncmFwaC52MS5Gb2xsb3dSZXF1ZX'
    'N0GiAuZHplcm90aC5ncmFwaC52MS5Gb2xsb3dSZXNwb25zZRJRCghVbmZvbGxvdxIhLmR6ZXJv'
    'dGguZ3JhcGgudjEuVW5mb2xsb3dSZXF1ZXN0GiIuZHplcm90aC5ncmFwaC52MS5VbmZvbGxvd1'
    'Jlc3BvbnNlEnQKEkxpc3RGb2xsb3dSZXF1ZXN0cxIrLmR6ZXJvdGguZ3JhcGgudjEuTGlzdEZv'
    'bGxvd1JlcXVlc3RzUmVxdWVzdBosLmR6ZXJvdGguZ3JhcGgudjEuTGlzdEZvbGxvd1JlcXVlc3'
    'RzUmVzcG9uc2UiA5ACARJ7ChZSZXNwb25kVG9Gb2xsb3dSZXF1ZXN0Ei8uZHplcm90aC5ncmFw'
    'aC52MS5SZXNwb25kVG9Gb2xsb3dSZXF1ZXN0UmVxdWVzdBowLmR6ZXJvdGguZ3JhcGgudjEuUm'
    'VzcG9uZFRvRm9sbG93UmVxdWVzdFJlc3BvbnNlEkgKBUJsb2NrEh4uZHplcm90aC5ncmFwaC52'
    'MS5CbG9ja1JlcXVlc3QaHy5kemVyb3RoLmdyYXBoLnYxLkJsb2NrUmVzcG9uc2USTgoHVW5ibG'
    '9jaxIgLmR6ZXJvdGguZ3JhcGgudjEuVW5ibG9ja1JlcXVlc3QaIS5kemVyb3RoLmdyYXBoLnYx'
    'LlVuYmxvY2tSZXNwb25zZRJFCgRNdXRlEh0uZHplcm90aC5ncmFwaC52MS5NdXRlUmVxdWVzdB'
    'oeLmR6ZXJvdGguZ3JhcGgudjEuTXV0ZVJlc3BvbnNlEksKBlVubXV0ZRIfLmR6ZXJvdGguZ3Jh'
    'cGgudjEuVW5tdXRlUmVxdWVzdBogLmR6ZXJvdGguZ3JhcGgudjEuVW5tdXRlUmVzcG9uc2USbg'
    'oQR2V0UmVsYXRpb25zaGlwcxIpLmR6ZXJvdGguZ3JhcGgudjEuR2V0UmVsYXRpb25zaGlwc1Jl'
    'cXVlc3QaKi5kemVyb3RoLmdyYXBoLnYxLkdldFJlbGF0aW9uc2hpcHNSZXNwb25zZSIDkAIBEo'
    'ABChZHZXRQcm9maWxlUmVsYXRpb25zaGlwEi8uZHplcm90aC5ncmFwaC52MS5HZXRQcm9maWxl'
    'UmVsYXRpb25zaGlwUmVxdWVzdBowLmR6ZXJvdGguZ3JhcGgudjEuR2V0UHJvZmlsZVJlbGF0aW'
    '9uc2hpcFJlc3BvbnNlIgOQAgESdAoSTGlzdFN1Z2dlc3RlZFVzZXJzEisuZHplcm90aC5ncmFw'
    'aC52MS5MaXN0U3VnZ2VzdGVkVXNlcnNSZXF1ZXN0GiwuZHplcm90aC5ncmFwaC52MS5MaXN0U3'
    'VnZ2VzdGVkVXNlcnNSZXNwb25zZSIDkAIBEmUKDUxpc3RGb2xsb3dlcnMSJi5kemVyb3RoLmdy'
    'YXBoLnYxLkxpc3RGb2xsb3dlcnNSZXF1ZXN0GicuZHplcm90aC5ncmFwaC52MS5MaXN0Rm9sbG'
    '93ZXJzUmVzcG9uc2UiA5ACARJlCg1MaXN0Rm9sbG93aW5nEiYuZHplcm90aC5ncmFwaC52MS5M'
    'aXN0Rm9sbG93aW5nUmVxdWVzdBonLmR6ZXJvdGguZ3JhcGgudjEuTGlzdEZvbGxvd2luZ1Jlc3'
    'BvbnNlIgOQAgESXwoLTGlzdE11dHVhbHMSJC5kemVyb3RoLmdyYXBoLnYxLkxpc3RNdXR1YWxz'
    'UmVxdWVzdBolLmR6ZXJvdGguZ3JhcGgudjEuTGlzdE11dHVhbHNSZXNwb25zZSIDkAIBEm4KEE'
    'xpc3RTaW1pbGFyVXNlcnMSKS5kemVyb3RoLmdyYXBoLnYxLkxpc3RTaW1pbGFyVXNlcnNSZXF1'
    'ZXN0GiouZHplcm90aC5ncmFwaC52MS5MaXN0U2ltaWxhclVzZXJzUmVzcG9uc2UiA5ACARJrCg'
    '9TZWFyY2hGb2xsb3dpbmcSKC5kemVyb3RoLmdyYXBoLnYxLlNlYXJjaEZvbGxvd2luZ1JlcXVl'
    'c3QaKS5kemVyb3RoLmdyYXBoLnYxLlNlYXJjaEZvbGxvd2luZ1Jlc3BvbnNlIgOQAgESbgoQTG'
    'lzdENvbW1vbkdyb3VuZBIpLmR6ZXJvdGguZ3JhcGgudjEuTGlzdENvbW1vbkdyb3VuZFJlcXVl'
    'c3QaKi5kemVyb3RoLmdyYXBoLnYxLkxpc3RDb21tb25Hcm91bmRSZXNwb25zZSIDkAIBEm4KEE'
    'xpc3RCbG9ja2VkVXNlcnMSKS5kemVyb3RoLmdyYXBoLnYxLkxpc3RCbG9ja2VkVXNlcnNSZXF1'
    'ZXN0GiouZHplcm90aC5ncmFwaC52MS5MaXN0QmxvY2tlZFVzZXJzUmVzcG9uc2UiA5ACARJoCg'
    '5MaXN0TXV0ZWRVc2VycxInLmR6ZXJvdGguZ3JhcGgudjEuTGlzdE11dGVkVXNlcnNSZXF1ZXN0'
    'GiguZHplcm90aC5ncmFwaC52MS5MaXN0TXV0ZWRVc2Vyc1Jlc3BvbnNlIgOQAgE=');
