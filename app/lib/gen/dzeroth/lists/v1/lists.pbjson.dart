// This is a generated file - do not edit.
//
// Generated from dzeroth/lists/v1/lists.proto.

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
    as $2;

import '../../common/v1/common.pbjson.dart' as $0;
import '../../graph/v1/graph.pbjson.dart' as $1;

@$core.Deprecated('Use listTopicDescriptor instead')
const ListTopic$json = {
  '1': 'ListTopic',
  '2': [
    {'1': 'LIST_TOPIC_UNSPECIFIED', '2': 0},
    {'1': 'LIST_TOPIC_FOOD', '2': 1},
    {'1': 'LIST_TOPIC_OUTDOORS', '2': 2},
    {'1': 'LIST_TOPIC_SPORTS', '2': 3},
    {'1': 'LIST_TOPIC_ART', '2': 4},
    {'1': 'LIST_TOPIC_CITY', '2': 5},
    {'1': 'LIST_TOPIC_READING', '2': 6},
  ],
};

/// Descriptor for `ListTopic`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List listTopicDescriptor = $convert.base64Decode(
    'CglMaXN0VG9waWMSGgoWTElTVF9UT1BJQ19VTlNQRUNJRklFRBAAEhMKD0xJU1RfVE9QSUNfRk'
    '9PRBABEhcKE0xJU1RfVE9QSUNfT1VURE9PUlMQAhIVChFMSVNUX1RPUElDX1NQT1JUUxADEhIK'
    'DkxJU1RfVE9QSUNfQVJUEAQSEwoPTElTVF9UT1BJQ19DSVRZEAUSFgoSTElTVF9UT1BJQ19SRU'
    'FESU5HEAY=');

@$core.Deprecated('Use listInfoDescriptor instead')
const ListInfo$json = {
  '1': 'ListInfo',
  '2': [
    {'1': 'list_id', '3': 1, '4': 1, '5': 9, '10': 'listId'},
    {
      '1': 'owner',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'owner'
    },
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'description', '3': 4, '4': 1, '5': 9, '10': 'description'},
    {'1': 'is_private', '3': 5, '4': 1, '5': 8, '10': 'isPrivate'},
    {'1': 'member_count', '3': 6, '4': 1, '5': 5, '10': 'memberCount'},
    {'1': 'pinned_by_viewer', '3': 7, '4': 1, '5': 8, '10': 'pinnedByViewer'},
    {'1': 'follower_count', '3': 8, '4': 1, '5': 5, '10': 'followerCount'},
    {
      '1': 'followed_by_viewer',
      '3': 9,
      '4': 1,
      '5': 8,
      '10': 'followedByViewer'
    },
    {
      '1': 'topic',
      '3': 10,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.lists.v1.ListTopic',
      '10': 'topic'
    },
  ],
};

/// Descriptor for `ListInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listInfoDescriptor = $convert.base64Decode(
    'CghMaXN0SW5mbxIXCgdsaXN0X2lkGAEgASgJUgZsaXN0SWQSNwoFb3duZXIYAiABKAsyIS5kem'
    'Vyb3RoLmNvbW1vbi52MS5BdXRob3JTbmFwc2hvdFIFb3duZXISEgoEbmFtZRgDIAEoCVIEbmFt'
    'ZRIgCgtkZXNjcmlwdGlvbhgEIAEoCVILZGVzY3JpcHRpb24SHQoKaXNfcHJpdmF0ZRgFIAEoCF'
    'IJaXNQcml2YXRlEiEKDG1lbWJlcl9jb3VudBgGIAEoBVILbWVtYmVyQ291bnQSKAoQcGlubmVk'
    'X2J5X3ZpZXdlchgHIAEoCFIOcGlubmVkQnlWaWV3ZXISJQoOZm9sbG93ZXJfY291bnQYCCABKA'
    'VSDWZvbGxvd2VyQ291bnQSLAoSZm9sbG93ZWRfYnlfdmlld2VyGAkgASgIUhBmb2xsb3dlZEJ5'
    'Vmlld2VyEjEKBXRvcGljGAogASgOMhsuZHplcm90aC5saXN0cy52MS5MaXN0VG9waWNSBXRvcG'
    'lj');

@$core.Deprecated('Use createListRequestDescriptor instead')
const CreateListRequest$json = {
  '1': 'CreateListRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'description', '3': 3, '4': 1, '5': 9, '10': 'description'},
    {
      '1': 'is_private',
      '3': 4,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'isPrivate',
      '17': true
    },
    {
      '1': 'topic',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.lists.v1.ListTopic',
      '10': 'topic'
    },
  ],
  '8': [
    {'1': '_is_private'},
  ],
};

/// Descriptor for `CreateListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createListRequestDescriptor = $convert.base64Decode(
    'ChFDcmVhdGVMaXN0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3Rlbm'
    'N5S2V5EhIKBG5hbWUYAiABKAlSBG5hbWUSIAoLZGVzY3JpcHRpb24YAyABKAlSC2Rlc2NyaXB0'
    'aW9uEiIKCmlzX3ByaXZhdGUYBCABKAhIAFIJaXNQcml2YXRliAEBEjEKBXRvcGljGAUgASgOMh'
    'suZHplcm90aC5saXN0cy52MS5MaXN0VG9waWNSBXRvcGljQg0KC19pc19wcml2YXRl');

@$core.Deprecated('Use createListResponseDescriptor instead')
const CreateListResponse$json = {
  '1': 'CreateListResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `CreateListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createListResponseDescriptor = $convert.base64Decode(
    'ChJDcmVhdGVMaXN0UmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdHMudjEuTG'
    'lzdEluZm9SBGxpc3Q=');

@$core.Deprecated('Use updateListRequestDescriptor instead')
const UpdateListRequest$json = {
  '1': 'UpdateListRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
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
      '1': 'is_private',
      '3': 5,
      '4': 1,
      '5': 8,
      '9': 2,
      '10': 'isPrivate',
      '17': true
    },
    {
      '1': 'topic',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.lists.v1.ListTopic',
      '9': 3,
      '10': 'topic',
      '17': true
    },
  ],
  '8': [
    {'1': '_name'},
    {'1': '_description'},
    {'1': '_is_private'},
    {'1': '_topic'},
  ],
};

/// Descriptor for `UpdateListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateListRequestDescriptor = $convert.base64Decode(
    'ChFVcGRhdGVMaXN0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3Rlbm'
    'N5S2V5EhcKB2xpc3RfaWQYAiABKAlSBmxpc3RJZBIXCgRuYW1lGAMgASgJSABSBG5hbWWIAQES'
    'JQoLZGVzY3JpcHRpb24YBCABKAlIAVILZGVzY3JpcHRpb26IAQESIgoKaXNfcHJpdmF0ZRgFIA'
    'EoCEgCUglpc1ByaXZhdGWIAQESNgoFdG9waWMYBiABKA4yGy5kemVyb3RoLmxpc3RzLnYxLkxp'
    'c3RUb3BpY0gDUgV0b3BpY4gBAUIHCgVfbmFtZUIOCgxfZGVzY3JpcHRpb25CDQoLX2lzX3ByaX'
    'ZhdGVCCAoGX3RvcGlj');

@$core.Deprecated('Use updateListResponseDescriptor instead')
const UpdateListResponse$json = {
  '1': 'UpdateListResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `UpdateListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateListResponseDescriptor = $convert.base64Decode(
    'ChJVcGRhdGVMaXN0UmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdHMudjEuTG'
    'lzdEluZm9SBGxpc3Q=');

@$core.Deprecated('Use deleteListRequestDescriptor instead')
const DeleteListRequest$json = {
  '1': 'DeleteListRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
  ],
};

/// Descriptor for `DeleteListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteListRequestDescriptor = $convert.base64Decode(
    'ChFEZWxldGVMaXN0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3Rlbm'
    'N5S2V5EhcKB2xpc3RfaWQYAiABKAlSBmxpc3RJZA==');

@$core.Deprecated('Use deleteListResponseDescriptor instead')
const DeleteListResponse$json = {
  '1': 'DeleteListResponse',
};

/// Descriptor for `DeleteListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteListResponseDescriptor =
    $convert.base64Decode('ChJEZWxldGVMaXN0UmVzcG9uc2U=');

@$core.Deprecated('Use getListRequestDescriptor instead')
const GetListRequest$json = {
  '1': 'GetListRequest',
  '2': [
    {'1': 'list_id', '3': 1, '4': 1, '5': 9, '10': 'listId'},
  ],
};

/// Descriptor for `GetListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getListRequestDescriptor = $convert
    .base64Decode('Cg5HZXRMaXN0UmVxdWVzdBIXCgdsaXN0X2lkGAEgASgJUgZsaXN0SWQ=');

@$core.Deprecated('Use getListResponseDescriptor instead')
const GetListResponse$json = {
  '1': 'GetListResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `GetListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getListResponseDescriptor = $convert.base64Decode(
    'Cg9HZXRMaXN0UmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdHMudjEuTGlzdE'
    'luZm9SBGxpc3Q=');

@$core.Deprecated('Use listUserListsRequestDescriptor instead')
const ListUserListsRequest$json = {
  '1': 'ListUserListsRequest',
  '2': [
    {'1': 'owner_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'ownerId'},
    {
      '1': 'contains_user_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'containsUserId'
    },
    {'1': 'page_size', '3': 3, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListUserListsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listUserListsRequestDescriptor = $convert.base64Decode(
    'ChRMaXN0VXNlckxpc3RzUmVxdWVzdBIfCghvd25lcl9pZBgBIAEoCUIE6OAYAVIHb3duZXJJZB'
    'IuChBjb250YWluc191c2VyX2lkGAIgASgJQgTo4BgBUg5jb250YWluc1VzZXJJZBIbCglwYWdl'
    'X3NpemUYAyABKAVSCHBhZ2VTaXplEh0KCnBhZ2VfdG9rZW4YBCABKAlSCXBhZ2VUb2tlbg==');

@$core.Deprecated('Use listUserListsResponseDescriptor instead')
const ListUserListsResponse$json = {
  '1': 'ListUserListsResponse',
  '2': [
    {
      '1': 'lists',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'lists'
    },
    {
      '1': 'containing_list_ids',
      '3': 2,
      '4': 3,
      '5': 9,
      '10': 'containingListIds'
    },
    {'1': 'next_page_token', '3': 3, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListUserListsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listUserListsResponseDescriptor = $convert.base64Decode(
    'ChVMaXN0VXNlckxpc3RzUmVzcG9uc2USMAoFbGlzdHMYASADKAsyGi5kemVyb3RoLmxpc3RzLn'
    'YxLkxpc3RJbmZvUgVsaXN0cxIuChNjb250YWluaW5nX2xpc3RfaWRzGAIgAygJUhFjb250YWlu'
    'aW5nTGlzdElkcxImCg9uZXh0X3BhZ2VfdG9rZW4YAyABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use addListMemberRequestDescriptor instead')
const AddListMemberRequest$json = {
  '1': 'AddListMemberRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
    {'1': 'user_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `AddListMemberRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addListMemberRequestDescriptor = $convert.base64Decode(
    'ChRBZGRMaXN0TWVtYmVyUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EhcKB2xpc3RfaWQYAiABKAlSBmxpc3RJZBIdCgd1c2VyX2lkGAMgASgJQgTo4BgB'
    'UgZ1c2VySWQ=');

@$core.Deprecated('Use addListMemberResponseDescriptor instead')
const AddListMemberResponse$json = {
  '1': 'AddListMemberResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `AddListMemberResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addListMemberResponseDescriptor = $convert.base64Decode(
    'ChVBZGRMaXN0TWVtYmVyUmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdHMudj'
    'EuTGlzdEluZm9SBGxpc3Q=');

@$core.Deprecated('Use removeListMemberRequestDescriptor instead')
const RemoveListMemberRequest$json = {
  '1': 'RemoveListMemberRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
    {'1': 'user_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `RemoveListMemberRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeListMemberRequestDescriptor = $convert.base64Decode(
    'ChdSZW1vdmVMaXN0TWVtYmVyUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW'
    '1wb3RlbmN5S2V5EhcKB2xpc3RfaWQYAiABKAlSBmxpc3RJZBIdCgd1c2VyX2lkGAMgASgJQgTo'
    '4BgBUgZ1c2VySWQ=');

@$core.Deprecated('Use removeListMemberResponseDescriptor instead')
const RemoveListMemberResponse$json = {
  '1': 'RemoveListMemberResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `RemoveListMemberResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeListMemberResponseDescriptor =
    $convert.base64Decode(
        'ChhSZW1vdmVMaXN0TWVtYmVyUmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdH'
        'MudjEuTGlzdEluZm9SBGxpc3Q=');

@$core.Deprecated('Use listListMembersRequestDescriptor instead')
const ListListMembersRequest$json = {
  '1': 'ListListMembersRequest',
  '2': [
    {'1': 'list_id', '3': 1, '4': 1, '5': 9, '10': 'listId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListListMembersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listListMembersRequestDescriptor = $convert.base64Decode(
    'ChZMaXN0TGlzdE1lbWJlcnNSZXF1ZXN0EhcKB2xpc3RfaWQYASABKAlSBmxpc3RJZBIbCglwYW'
    'dlX3NpemUYAiABKAVSCHBhZ2VTaXplEh0KCnBhZ2VfdG9rZW4YAyABKAlSCXBhZ2VUb2tlbg==');

@$core.Deprecated('Use listListMembersResponseDescriptor instead')
const ListListMembersResponse$json = {
  '1': 'ListListMembersResponse',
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

/// Descriptor for `ListListMembersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listListMembersResponseDescriptor = $convert.base64Decode(
    'ChdMaXN0TGlzdE1lbWJlcnNSZXNwb25zZRI0CgV1c2VycxgBIAMoCzIeLmR6ZXJvdGguZ3JhcG'
    'gudjEuVXNlckxpc3RJdGVtUgV1c2VycxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQ'
    'YWdlVG9rZW4=');

@$core.Deprecated('Use followListRequestDescriptor instead')
const FollowListRequest$json = {
  '1': 'FollowListRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
  ],
};

/// Descriptor for `FollowListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List followListRequestDescriptor = $convert.base64Decode(
    'ChFGb2xsb3dMaXN0UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3Rlbm'
    'N5S2V5EhcKB2xpc3RfaWQYAiABKAlSBmxpc3RJZA==');

@$core.Deprecated('Use followListResponseDescriptor instead')
const FollowListResponse$json = {
  '1': 'FollowListResponse',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'list'
    },
  ],
};

/// Descriptor for `FollowListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List followListResponseDescriptor = $convert.base64Decode(
    'ChJGb2xsb3dMaXN0UmVzcG9uc2USLgoEbGlzdBgBIAEoCzIaLmR6ZXJvdGgubGlzdHMudjEuTG'
    'lzdEluZm9SBGxpc3Q=');

@$core.Deprecated('Use unfollowListRequestDescriptor instead')
const UnfollowListRequest$json = {
  '1': 'UnfollowListRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'list_id', '3': 2, '4': 1, '5': 9, '10': 'listId'},
  ],
};

/// Descriptor for `UnfollowListRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unfollowListRequestDescriptor = $convert.base64Decode(
    'ChNVbmZvbGxvd0xpc3RSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbXBvdG'
    'VuY3lLZXkSFwoHbGlzdF9pZBgCIAEoCVIGbGlzdElk');

@$core.Deprecated('Use unfollowListResponseDescriptor instead')
const UnfollowListResponse$json = {
  '1': 'UnfollowListResponse',
};

/// Descriptor for `UnfollowListResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unfollowListResponseDescriptor =
    $convert.base64Decode('ChRVbmZvbGxvd0xpc3RSZXNwb25zZQ==');

@$core.Deprecated('Use listFollowedListsRequestDescriptor instead')
const ListFollowedListsRequest$json = {
  '1': 'ListFollowedListsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListFollowedListsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowedListsRequestDescriptor =
    $convert.base64Decode(
        'ChhMaXN0Rm9sbG93ZWRMaXN0c1JlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZR'
        'IdCgpwYWdlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use listFollowedListsResponseDescriptor instead')
const ListFollowedListsResponse$json = {
  '1': 'ListFollowedListsResponse',
  '2': [
    {
      '1': 'lists',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'lists'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListFollowedListsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listFollowedListsResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0Rm9sbG93ZWRMaXN0c1Jlc3BvbnNlEjAKBWxpc3RzGAEgAygLMhouZHplcm90aC5saX'
    'N0cy52MS5MaXN0SW5mb1IFbGlzdHMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFn'
    'ZVRva2Vu');

@$core.Deprecated('Use discoverListsRequestDescriptor instead')
const DiscoverListsRequest$json = {
  '1': 'DiscoverListsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {
      '1': 'topic',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.lists.v1.ListTopic',
      '10': 'topic'
    },
  ],
};

/// Descriptor for `DiscoverListsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List discoverListsRequestDescriptor = $convert.base64Decode(
    'ChREaXNjb3Zlckxpc3RzUmVxdWVzdBIbCglwYWdlX3NpemUYASABKAVSCHBhZ2VTaXplEh0KCn'
    'BhZ2VfdG9rZW4YAiABKAlSCXBhZ2VUb2tlbhIxCgV0b3BpYxgDIAEoDjIbLmR6ZXJvdGgubGlz'
    'dHMudjEuTGlzdFRvcGljUgV0b3BpYw==');

@$core.Deprecated('Use discoverListsResponseDescriptor instead')
const DiscoverListsResponse$json = {
  '1': 'DiscoverListsResponse',
  '2': [
    {
      '1': 'lists',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.lists.v1.ListInfo',
      '10': 'lists'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `DiscoverListsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List discoverListsResponseDescriptor = $convert.base64Decode(
    'ChVEaXNjb3Zlckxpc3RzUmVzcG9uc2USMAoFbGlzdHMYASADKAsyGi5kemVyb3RoLmxpc3RzLn'
    'YxLkxpc3RJbmZvUgVsaXN0cxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9r'
    'ZW4=');

@$core.Deprecated('Use listSuggestedMembersRequestDescriptor instead')
const ListSuggestedMembersRequest$json = {
  '1': 'ListSuggestedMembersRequest',
  '2': [
    {'1': 'list_id', '3': 1, '4': 1, '5': 9, '10': 'listId'},
    {'1': 'max_results', '3': 2, '4': 1, '5': 5, '10': 'maxResults'},
  ],
};

/// Descriptor for `ListSuggestedMembersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSuggestedMembersRequestDescriptor =
    $convert.base64Decode(
        'ChtMaXN0U3VnZ2VzdGVkTWVtYmVyc1JlcXVlc3QSFwoHbGlzdF9pZBgBIAEoCVIGbGlzdElkEh'
        '8KC21heF9yZXN1bHRzGAIgASgFUgptYXhSZXN1bHRz');

@$core.Deprecated('Use listSuggestedMembersResponseDescriptor instead')
const ListSuggestedMembersResponse$json = {
  '1': 'ListSuggestedMembersResponse',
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

/// Descriptor for `ListSuggestedMembersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSuggestedMembersResponseDescriptor =
    $convert.base64Decode(
        'ChxMaXN0U3VnZ2VzdGVkTWVtYmVyc1Jlc3BvbnNlEjQKBXVzZXJzGAEgAygLMh4uZHplcm90aC'
        '5ncmFwaC52MS5Vc2VyTGlzdEl0ZW1SBXVzZXJz');

const $core.Map<$core.String, $core.dynamic> ListServiceBase$json = {
  '1': 'ListService',
  '2': [
    {
      '1': 'CreateList',
      '2': '.dzeroth.lists.v1.CreateListRequest',
      '3': '.dzeroth.lists.v1.CreateListResponse'
    },
    {
      '1': 'UpdateList',
      '2': '.dzeroth.lists.v1.UpdateListRequest',
      '3': '.dzeroth.lists.v1.UpdateListResponse'
    },
    {
      '1': 'DeleteList',
      '2': '.dzeroth.lists.v1.DeleteListRequest',
      '3': '.dzeroth.lists.v1.DeleteListResponse'
    },
    {
      '1': 'GetList',
      '2': '.dzeroth.lists.v1.GetListRequest',
      '3': '.dzeroth.lists.v1.GetListResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListUserLists',
      '2': '.dzeroth.lists.v1.ListUserListsRequest',
      '3': '.dzeroth.lists.v1.ListUserListsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'AddListMember',
      '2': '.dzeroth.lists.v1.AddListMemberRequest',
      '3': '.dzeroth.lists.v1.AddListMemberResponse'
    },
    {
      '1': 'RemoveListMember',
      '2': '.dzeroth.lists.v1.RemoveListMemberRequest',
      '3': '.dzeroth.lists.v1.RemoveListMemberResponse'
    },
    {
      '1': 'ListListMembers',
      '2': '.dzeroth.lists.v1.ListListMembersRequest',
      '3': '.dzeroth.lists.v1.ListListMembersResponse',
      '4': {'34': 1},
    },
    {
      '1': 'FollowList',
      '2': '.dzeroth.lists.v1.FollowListRequest',
      '3': '.dzeroth.lists.v1.FollowListResponse'
    },
    {
      '1': 'UnfollowList',
      '2': '.dzeroth.lists.v1.UnfollowListRequest',
      '3': '.dzeroth.lists.v1.UnfollowListResponse'
    },
    {
      '1': 'ListFollowedLists',
      '2': '.dzeroth.lists.v1.ListFollowedListsRequest',
      '3': '.dzeroth.lists.v1.ListFollowedListsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'DiscoverLists',
      '2': '.dzeroth.lists.v1.DiscoverListsRequest',
      '3': '.dzeroth.lists.v1.DiscoverListsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListSuggestedMembers',
      '2': '.dzeroth.lists.v1.ListSuggestedMembersRequest',
      '3': '.dzeroth.lists.v1.ListSuggestedMembersResponse',
      '4': {'34': 1},
    },
  ],
};

@$core.Deprecated('Use listServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    ListServiceBase$messageJson = {
  '.dzeroth.lists.v1.CreateListRequest': CreateListRequest$json,
  '.dzeroth.lists.v1.CreateListResponse': CreateListResponse$json,
  '.dzeroth.lists.v1.ListInfo': ListInfo$json,
  '.dzeroth.common.v1.AuthorSnapshot': $0.AuthorSnapshot$json,
  '.dzeroth.lists.v1.UpdateListRequest': UpdateListRequest$json,
  '.dzeroth.lists.v1.UpdateListResponse': UpdateListResponse$json,
  '.dzeroth.lists.v1.DeleteListRequest': DeleteListRequest$json,
  '.dzeroth.lists.v1.DeleteListResponse': DeleteListResponse$json,
  '.dzeroth.lists.v1.GetListRequest': GetListRequest$json,
  '.dzeroth.lists.v1.GetListResponse': GetListResponse$json,
  '.dzeroth.lists.v1.ListUserListsRequest': ListUserListsRequest$json,
  '.dzeroth.lists.v1.ListUserListsResponse': ListUserListsResponse$json,
  '.dzeroth.lists.v1.AddListMemberRequest': AddListMemberRequest$json,
  '.dzeroth.lists.v1.AddListMemberResponse': AddListMemberResponse$json,
  '.dzeroth.lists.v1.RemoveListMemberRequest': RemoveListMemberRequest$json,
  '.dzeroth.lists.v1.RemoveListMemberResponse': RemoveListMemberResponse$json,
  '.dzeroth.lists.v1.ListListMembersRequest': ListListMembersRequest$json,
  '.dzeroth.lists.v1.ListListMembersResponse': ListListMembersResponse$json,
  '.dzeroth.graph.v1.UserListItem': $1.UserListItem$json,
  '.google.protobuf.Timestamp': $2.Timestamp$json,
  '.dzeroth.graph.v1.Relationship': $1.Relationship$json,
  '.dzeroth.lists.v1.FollowListRequest': FollowListRequest$json,
  '.dzeroth.lists.v1.FollowListResponse': FollowListResponse$json,
  '.dzeroth.lists.v1.UnfollowListRequest': UnfollowListRequest$json,
  '.dzeroth.lists.v1.UnfollowListResponse': UnfollowListResponse$json,
  '.dzeroth.lists.v1.ListFollowedListsRequest': ListFollowedListsRequest$json,
  '.dzeroth.lists.v1.ListFollowedListsResponse': ListFollowedListsResponse$json,
  '.dzeroth.lists.v1.DiscoverListsRequest': DiscoverListsRequest$json,
  '.dzeroth.lists.v1.DiscoverListsResponse': DiscoverListsResponse$json,
  '.dzeroth.lists.v1.ListSuggestedMembersRequest':
      ListSuggestedMembersRequest$json,
  '.dzeroth.lists.v1.ListSuggestedMembersResponse':
      ListSuggestedMembersResponse$json,
};

/// Descriptor for `ListService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List listServiceDescriptor = $convert.base64Decode(
    'CgtMaXN0U2VydmljZRJXCgpDcmVhdGVMaXN0EiMuZHplcm90aC5saXN0cy52MS5DcmVhdGVMaX'
    'N0UmVxdWVzdBokLmR6ZXJvdGgubGlzdHMudjEuQ3JlYXRlTGlzdFJlc3BvbnNlElcKClVwZGF0'
    'ZUxpc3QSIy5kemVyb3RoLmxpc3RzLnYxLlVwZGF0ZUxpc3RSZXF1ZXN0GiQuZHplcm90aC5saX'
    'N0cy52MS5VcGRhdGVMaXN0UmVzcG9uc2USVwoKRGVsZXRlTGlzdBIjLmR6ZXJvdGgubGlzdHMu'
    'djEuRGVsZXRlTGlzdFJlcXVlc3QaJC5kemVyb3RoLmxpc3RzLnYxLkRlbGV0ZUxpc3RSZXNwb2'
    '5zZRJTCgdHZXRMaXN0EiAuZHplcm90aC5saXN0cy52MS5HZXRMaXN0UmVxdWVzdBohLmR6ZXJv'
    'dGgubGlzdHMudjEuR2V0TGlzdFJlc3BvbnNlIgOQAgESZQoNTGlzdFVzZXJMaXN0cxImLmR6ZX'
    'JvdGgubGlzdHMudjEuTGlzdFVzZXJMaXN0c1JlcXVlc3QaJy5kemVyb3RoLmxpc3RzLnYxLkxp'
    'c3RVc2VyTGlzdHNSZXNwb25zZSIDkAIBEmAKDUFkZExpc3RNZW1iZXISJi5kemVyb3RoLmxpc3'
    'RzLnYxLkFkZExpc3RNZW1iZXJSZXF1ZXN0GicuZHplcm90aC5saXN0cy52MS5BZGRMaXN0TWVt'
    'YmVyUmVzcG9uc2USaQoQUmVtb3ZlTGlzdE1lbWJlchIpLmR6ZXJvdGgubGlzdHMudjEuUmVtb3'
    'ZlTGlzdE1lbWJlclJlcXVlc3QaKi5kemVyb3RoLmxpc3RzLnYxLlJlbW92ZUxpc3RNZW1iZXJS'
    'ZXNwb25zZRJrCg9MaXN0TGlzdE1lbWJlcnMSKC5kemVyb3RoLmxpc3RzLnYxLkxpc3RMaXN0TW'
    'VtYmVyc1JlcXVlc3QaKS5kemVyb3RoLmxpc3RzLnYxLkxpc3RMaXN0TWVtYmVyc1Jlc3BvbnNl'
    'IgOQAgESVwoKRm9sbG93TGlzdBIjLmR6ZXJvdGgubGlzdHMudjEuRm9sbG93TGlzdFJlcXVlc3'
    'QaJC5kemVyb3RoLmxpc3RzLnYxLkZvbGxvd0xpc3RSZXNwb25zZRJdCgxVbmZvbGxvd0xpc3QS'
    'JS5kemVyb3RoLmxpc3RzLnYxLlVuZm9sbG93TGlzdFJlcXVlc3QaJi5kemVyb3RoLmxpc3RzLn'
    'YxLlVuZm9sbG93TGlzdFJlc3BvbnNlEnEKEUxpc3RGb2xsb3dlZExpc3RzEiouZHplcm90aC5s'
    'aXN0cy52MS5MaXN0Rm9sbG93ZWRMaXN0c1JlcXVlc3QaKy5kemVyb3RoLmxpc3RzLnYxLkxpc3'
    'RGb2xsb3dlZExpc3RzUmVzcG9uc2UiA5ACARJlCg1EaXNjb3Zlckxpc3RzEiYuZHplcm90aC5s'
    'aXN0cy52MS5EaXNjb3Zlckxpc3RzUmVxdWVzdBonLmR6ZXJvdGgubGlzdHMudjEuRGlzY292ZX'
    'JMaXN0c1Jlc3BvbnNlIgOQAgESegoUTGlzdFN1Z2dlc3RlZE1lbWJlcnMSLS5kemVyb3RoLmxp'
    'c3RzLnYxLkxpc3RTdWdnZXN0ZWRNZW1iZXJzUmVxdWVzdBouLmR6ZXJvdGgubGlzdHMudjEuTG'
    'lzdFN1Z2dlc3RlZE1lbWJlcnNSZXNwb25zZSIDkAIB');
