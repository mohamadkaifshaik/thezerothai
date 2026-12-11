// This is a generated file - do not edit.
//
// Generated from dzeroth/stories/v1/stories.proto.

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

@$core.Deprecated('Use storyTypeDescriptor instead')
const StoryType$json = {
  '1': 'StoryType',
  '2': [
    {'1': 'STORY_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'STORY_TYPE_EVENT', '2': 1},
    {'1': 'STORY_TYPE_CLAIM', '2': 2},
  ],
};

/// Descriptor for `StoryType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyTypeDescriptor = $convert.base64Decode(
    'CglTdG9yeVR5cGUSGgoWU1RPUllfVFlQRV9VTlNQRUNJRklFRBAAEhQKEFNUT1JZX1RZUEVfRV'
    'ZFTlQQARIUChBTVE9SWV9UWVBFX0NMQUlNEAI=');

@$core.Deprecated('Use storyStatusDescriptor instead')
const StoryStatus$json = {
  '1': 'StoryStatus',
  '2': [
    {'1': 'STORY_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'STORY_STATUS_DEVELOPING', '2': 1},
    {'1': 'STORY_STATUS_VERIFIED', '2': 2},
    {'1': 'STORY_STATUS_DISPUTED', '2': 3},
    {'1': 'STORY_STATUS_SCAM_WARNING', '2': 4},
  ],
};

/// Descriptor for `StoryStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyStatusDescriptor = $convert.base64Decode(
    'CgtTdG9yeVN0YXR1cxIcChhTVE9SWV9TVEFUVVNfVU5TUEVDSUZJRUQQABIbChdTVE9SWV9TVE'
    'FUVVNfREVWRUxPUElORxABEhkKFVNUT1JZX1NUQVRVU19WRVJJRklFRBACEhkKFVNUT1JZX1NU'
    'QVRVU19ESVNQVVRFRBADEh0KGVNUT1JZX1NUQVRVU19TQ0FNX1dBUk5JTkcQBA==');

@$core.Deprecated('Use storyPhaseDescriptor instead')
const StoryPhase$json = {
  '1': 'StoryPhase',
  '2': [
    {'1': 'STORY_PHASE_UNSPECIFIED', '2': 0},
    {'1': 'STORY_PHASE_BEFORE', '2': 1},
    {'1': 'STORY_PHASE_AFTER', '2': 2},
  ],
};

/// Descriptor for `StoryPhase`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyPhaseDescriptor = $convert.base64Decode(
    'CgpTdG9yeVBoYXNlEhsKF1NUT1JZX1BIQVNFX1VOU1BFQ0lGSUVEEAASFgoSU1RPUllfUEhBU0'
    'VfQkVGT1JFEAESFQoRU1RPUllfUEhBU0VfQUZURVIQAg==');

@$core.Deprecated('Use storyNodeStatusDescriptor instead')
const StoryNodeStatus$json = {
  '1': 'StoryNodeStatus',
  '2': [
    {'1': 'STORY_NODE_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'STORY_NODE_STATUS_PENDING', '2': 1},
    {'1': 'STORY_NODE_STATUS_PUBLISHED', '2': 2},
    {'1': 'STORY_NODE_STATUS_REJECTED', '2': 3},
    {'1': 'STORY_NODE_STATUS_FLAGGED_FOR_REVIEW', '2': 4},
  ],
};

/// Descriptor for `StoryNodeStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyNodeStatusDescriptor = $convert.base64Decode(
    'Cg9TdG9yeU5vZGVTdGF0dXMSIQodU1RPUllfTk9ERV9TVEFUVVNfVU5TUEVDSUZJRUQQABIdCh'
    'lTVE9SWV9OT0RFX1NUQVRVU19QRU5ESU5HEAESHwobU1RPUllfTk9ERV9TVEFUVVNfUFVCTElT'
    'SEVEEAISHgoaU1RPUllfTk9ERV9TVEFUVVNfUkVKRUNURUQQAxIoCiRTVE9SWV9OT0RFX1NUQV'
    'RVU19GTEFHR0VEX0ZPUl9SRVZJRVcQBA==');

@$core.Deprecated('Use storyVoteDescriptor instead')
const StoryVote$json = {
  '1': 'StoryVote',
  '2': [
    {'1': 'STORY_VOTE_UNSPECIFIED', '2': 0},
    {'1': 'STORY_VOTE_HELPFUL', '2': 1},
    {'1': 'STORY_VOTE_UNHELPFUL', '2': 2},
    {'1': 'STORY_VOTE_NO_CONTEXT_NEEDED', '2': 3},
  ],
};

/// Descriptor for `StoryVote`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyVoteDescriptor = $convert.base64Decode(
    'CglTdG9yeVZvdGUSGgoWU1RPUllfVk9URV9VTlNQRUNJRklFRBAAEhYKElNUT1JZX1ZPVEVfSE'
    'VMUEZVTBABEhgKFFNUT1JZX1ZPVEVfVU5IRUxQRlVMEAISIAocU1RPUllfVk9URV9OT19DT05U'
    'RVhUX05FRURFRBAD');

@$core.Deprecated('Use storySummaryDescriptor instead')
const StorySummary$json = {
  '1': 'StorySummary',
  '2': [
    {'1': 'story_id', '3': 1, '4': 1, '5': 9, '10': 'storyId'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'status',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryStatus',
      '10': 'status'
    },
    {
      '1': 'story_type',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryType',
      '10': 'storyType'
    },
    {
      '1': 'published_node_count',
      '3': 5,
      '4': 1,
      '5': 5,
      '10': 'publishedNodeCount'
    },
    {'1': 'is_misleading', '3': 6, '4': 1, '5': 8, '10': 'isMisleading'},
  ],
};

/// Descriptor for `StorySummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List storySummaryDescriptor = $convert.base64Decode(
    'CgxTdG9yeVN1bW1hcnkSGQoIc3RvcnlfaWQYASABKAlSB3N0b3J5SWQSFAoFdGl0bGUYAiABKA'
    'lSBXRpdGxlEjcKBnN0YXR1cxgDIAEoDjIfLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVN0YXR1'
    'c1IGc3RhdHVzEjwKCnN0b3J5X3R5cGUYBCABKA4yHS5kemVyb3RoLnN0b3JpZXMudjEuU3Rvcn'
    'lUeXBlUglzdG9yeVR5cGUSMAoUcHVibGlzaGVkX25vZGVfY291bnQYBSABKAVSEnB1Ymxpc2hl'
    'ZE5vZGVDb3VudBIjCg1pc19taXNsZWFkaW5nGAYgASgIUgxpc01pc2xlYWRpbmc=');

@$core.Deprecated('Use storyNodeDescriptor instead')
const StoryNode$json = {
  '1': 'StoryNode',
  '2': [
    {'1': 'node_id', '3': 1, '4': 1, '5': 9, '10': 'nodeId'},
    {
      '1': 'phase',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryPhase',
      '10': 'phase'
    },
    {'1': 'summary', '3': 3, '4': 1, '5': 9, '10': 'summary'},
    {'1': 'source_url', '3': 4, '4': 1, '5': 9, '10': 'sourceUrl'},
    {
      '1': 'status',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryNodeStatus',
      '10': 'status'
    },
    {'1': 'helpful_count', '3': 6, '4': 1, '5': 5, '10': 'helpfulCount'},
    {'1': 'unhelpful_count', '3': 7, '4': 1, '5': 5, '10': 'unhelpfulCount'},
    {
      '1': 'no_context_needed_count',
      '3': 8,
      '4': 1,
      '5': 5,
      '10': 'noContextNeededCount'
    },
    {
      '1': 'created_at',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'authored_by_viewer',
      '3': 10,
      '4': 1,
      '5': 8,
      '10': 'authoredByViewer'
    },
    {
      '1': 'viewer_vote',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryVote',
      '10': 'viewerVote'
    },
    {
      '1': 'reported_by_viewer',
      '3': 12,
      '4': 1,
      '5': 8,
      '10': 'reportedByViewer'
    },
    {'1': 'source_domain', '3': 13, '4': 1, '5': 9, '10': 'sourceDomain'},
  ],
};

/// Descriptor for `StoryNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List storyNodeDescriptor = $convert.base64Decode(
    'CglTdG9yeU5vZGUSFwoHbm9kZV9pZBgBIAEoCVIGbm9kZUlkEjQKBXBoYXNlGAIgASgOMh4uZH'
    'plcm90aC5zdG9yaWVzLnYxLlN0b3J5UGhhc2VSBXBoYXNlEhgKB3N1bW1hcnkYAyABKAlSB3N1'
    'bW1hcnkSHQoKc291cmNlX3VybBgEIAEoCVIJc291cmNlVXJsEjsKBnN0YXR1cxgFIAEoDjIjLm'
    'R6ZXJvdGguc3Rvcmllcy52MS5TdG9yeU5vZGVTdGF0dXNSBnN0YXR1cxIjCg1oZWxwZnVsX2Nv'
    'dW50GAYgASgFUgxoZWxwZnVsQ291bnQSJwoPdW5oZWxwZnVsX2NvdW50GAcgASgFUg51bmhlbH'
    'BmdWxDb3VudBI1Chdub19jb250ZXh0X25lZWRlZF9jb3VudBgIIAEoBVIUbm9Db250ZXh0TmVl'
    'ZGVkQ291bnQSOQoKY3JlYXRlZF9hdBgJIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbX'
    'BSCWNyZWF0ZWRBdBIsChJhdXRob3JlZF9ieV92aWV3ZXIYCiABKAhSEGF1dGhvcmVkQnlWaWV3'
    'ZXISPgoLdmlld2VyX3ZvdGUYCyABKA4yHS5kemVyb3RoLnN0b3JpZXMudjEuU3RvcnlWb3RlUg'
    'p2aWV3ZXJWb3RlEiwKEnJlcG9ydGVkX2J5X3ZpZXdlchgMIAEoCFIQcmVwb3J0ZWRCeVZpZXdl'
    'chIjCg1zb3VyY2VfZG9tYWluGA0gASgJUgxzb3VyY2VEb21haW4=');

@$core.Deprecated('Use storyDescriptor instead')
const Story$json = {
  '1': 'Story',
  '2': [
    {
      '1': 'summary',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StorySummary',
      '10': 'summary'
    },
    {
      '1': 'created_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'updated_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
  ],
};

/// Descriptor for `Story`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List storyDescriptor = $convert.base64Decode(
    'CgVTdG9yeRI6CgdzdW1tYXJ5GAEgASgLMiAuZHplcm90aC5zdG9yaWVzLnYxLlN0b3J5U3VtbW'
    'FyeVIHc3VtbWFyeRI5CgpjcmVhdGVkX2F0GAIgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVz'
    'dGFtcFIJY3JlYXRlZEF0EjkKCnVwZGF0ZWRfYXQYAyABKAsyGi5nb29nbGUucHJvdG9idWYuVG'
    'ltZXN0YW1wUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use getStoryRequestDescriptor instead')
const GetStoryRequest$json = {
  '1': 'GetStoryRequest',
  '2': [
    {'1': 'story_id', '3': 1, '4': 1, '5': 9, '10': 'storyId'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `GetStoryRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStoryRequestDescriptor = $convert.base64Decode(
    'Cg9HZXRTdG9yeVJlcXVlc3QSGQoIc3RvcnlfaWQYASABKAlSB3N0b3J5SWQSFwoHcG9zdF9pZB'
    'gCIAEoCVIGcG9zdElk');

@$core.Deprecated('Use getStoryResponseDescriptor instead')
const GetStoryResponse$json = {
  '1': 'GetStoryResponse',
  '2': [
    {
      '1': 'story',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.Story',
      '10': 'story'
    },
    {
      '1': 'published',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'published'
    },
    {
      '1': 'pending',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'pending'
    },
  ],
};

/// Descriptor for `GetStoryResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStoryResponseDescriptor = $convert.base64Decode(
    'ChBHZXRTdG9yeVJlc3BvbnNlEi8KBXN0b3J5GAEgASgLMhkuZHplcm90aC5zdG9yaWVzLnYxLl'
    'N0b3J5UgVzdG9yeRI7CglwdWJsaXNoZWQYAiADKAsyHS5kemVyb3RoLnN0b3JpZXMudjEuU3Rv'
    'cnlOb2RlUglwdWJsaXNoZWQSNwoHcGVuZGluZxgDIAMoCzIdLmR6ZXJvdGguc3Rvcmllcy52MS'
    '5TdG9yeU5vZGVSB3BlbmRpbmc=');

@$core.Deprecated('Use addStoryNodeRequestDescriptor instead')
const AddStoryNodeRequest$json = {
  '1': 'AddStoryNodeRequest',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'story_id', '3': 2, '4': 1, '5': 9, '10': 'storyId'},
    {'1': 'title', '3': 3, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'story_type',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryType',
      '10': 'storyType'
    },
    {
      '1': 'phase',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryPhase',
      '10': 'phase'
    },
    {'1': 'summary', '3': 6, '4': 1, '5': 9, '10': 'summary'},
    {'1': 'source_url', '3': 7, '4': 1, '5': 9, '10': 'sourceUrl'},
    {'1': 'idempotency_key', '3': 8, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `AddStoryNodeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addStoryNodeRequestDescriptor = $convert.base64Decode(
    'ChNBZGRTdG9yeU5vZGVSZXF1ZXN0EhcKB3Bvc3RfaWQYASABKAlSBnBvc3RJZBIZCghzdG9yeV'
    '9pZBgCIAEoCVIHc3RvcnlJZBIUCgV0aXRsZRgDIAEoCVIFdGl0bGUSPAoKc3RvcnlfdHlwZRgE'
    'IAEoDjIdLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVR5cGVSCXN0b3J5VHlwZRI0CgVwaGFzZR'
    'gFIAEoDjIeLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVBoYXNlUgVwaGFzZRIYCgdzdW1tYXJ5'
    'GAYgASgJUgdzdW1tYXJ5Eh0KCnNvdXJjZV91cmwYByABKAlSCXNvdXJjZVVybBInCg9pZGVtcG'
    '90ZW5jeV9rZXkYCCABKAlSDmlkZW1wb3RlbmN5S2V5');

@$core.Deprecated('Use addStoryNodeResponseDescriptor instead')
const AddStoryNodeResponse$json = {
  '1': 'AddStoryNodeResponse',
  '2': [
    {
      '1': 'story',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StorySummary',
      '10': 'story'
    },
    {
      '1': 'node',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'node'
    },
  ],
};

/// Descriptor for `AddStoryNodeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addStoryNodeResponseDescriptor = $convert.base64Decode(
    'ChRBZGRTdG9yeU5vZGVSZXNwb25zZRI2CgVzdG9yeRgBIAEoCzIgLmR6ZXJvdGguc3Rvcmllcy'
    '52MS5TdG9yeVN1bW1hcnlSBXN0b3J5EjEKBG5vZGUYAiABKAsyHS5kemVyb3RoLnN0b3JpZXMu'
    'djEuU3RvcnlOb2RlUgRub2Rl');

@$core.Deprecated('Use voteStoryNodeRequestDescriptor instead')
const VoteStoryNodeRequest$json = {
  '1': 'VoteStoryNodeRequest',
  '2': [
    {'1': 'node_id', '3': 1, '4': 1, '5': 9, '10': 'nodeId'},
    {
      '1': 'vote',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryVote',
      '10': 'vote'
    },
    {'1': 'idempotency_key', '3': 3, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_token', '3': 4, '4': 1, '5': 9, '10': 'deviceToken'},
    {'1': 'post_id', '3': 5, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `VoteStoryNodeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteStoryNodeRequestDescriptor = $convert.base64Decode(
    'ChRWb3RlU3RvcnlOb2RlUmVxdWVzdBIXCgdub2RlX2lkGAEgASgJUgZub2RlSWQSMQoEdm90ZR'
    'gCIAEoDjIdLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVZvdGVSBHZvdGUSJwoPaWRlbXBvdGVu'
    'Y3lfa2V5GAMgASgJUg5pZGVtcG90ZW5jeUtleRIhCgxkZXZpY2VfdG9rZW4YBCABKAlSC2Rldm'
    'ljZVRva2VuEhcKB3Bvc3RfaWQYBSABKAlSBnBvc3RJZA==');

@$core.Deprecated('Use voteStoryNodeResponseDescriptor instead')
const VoteStoryNodeResponse$json = {
  '1': 'VoteStoryNodeResponse',
  '2': [
    {
      '1': 'node',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'node'
    },
    {
      '1': 'story',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StorySummary',
      '10': 'story'
    },
  ],
};

/// Descriptor for `VoteStoryNodeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteStoryNodeResponseDescriptor = $convert.base64Decode(
    'ChVWb3RlU3RvcnlOb2RlUmVzcG9uc2USMQoEbm9kZRgBIAEoCzIdLmR6ZXJvdGguc3Rvcmllcy'
    '52MS5TdG9yeU5vZGVSBG5vZGUSNgoFc3RvcnkYAiABKAsyIC5kemVyb3RoLnN0b3JpZXMudjEu'
    'U3RvcnlTdW1tYXJ5UgVzdG9yeQ==');

@$core.Deprecated('Use reportStoryNodeRequestDescriptor instead')
const ReportStoryNodeRequest$json = {
  '1': 'ReportStoryNodeRequest',
  '2': [
    {'1': 'node_id', '3': 1, '4': 1, '5': 9, '10': 'nodeId'},
    {'1': 'idempotency_key', '3': 2, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_token', '3': 3, '4': 1, '5': 9, '10': 'deviceToken'},
    {'1': 'post_id', '3': 4, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `ReportStoryNodeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportStoryNodeRequestDescriptor = $convert.base64Decode(
    'ChZSZXBvcnRTdG9yeU5vZGVSZXF1ZXN0EhcKB25vZGVfaWQYASABKAlSBm5vZGVJZBInCg9pZG'
    'VtcG90ZW5jeV9rZXkYAiABKAlSDmlkZW1wb3RlbmN5S2V5EiEKDGRldmljZV90b2tlbhgDIAEo'
    'CVILZGV2aWNlVG9rZW4SFwoHcG9zdF9pZBgEIAEoCVIGcG9zdElk');

@$core.Deprecated('Use reportStoryNodeResponseDescriptor instead')
const ReportStoryNodeResponse$json = {
  '1': 'ReportStoryNodeResponse',
};

/// Descriptor for `ReportStoryNodeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportStoryNodeResponseDescriptor =
    $convert.base64Decode('ChdSZXBvcnRTdG9yeU5vZGVSZXNwb25zZQ==');

const $core.Map<$core.String, $core.dynamic> StoryServiceBase$json = {
  '1': 'StoryService',
  '2': [
    {
      '1': 'GetStory',
      '2': '.dzeroth.stories.v1.GetStoryRequest',
      '3': '.dzeroth.stories.v1.GetStoryResponse',
      '4': {'34': 1},
    },
    {
      '1': 'AddStoryNode',
      '2': '.dzeroth.stories.v1.AddStoryNodeRequest',
      '3': '.dzeroth.stories.v1.AddStoryNodeResponse'
    },
    {
      '1': 'VoteStoryNode',
      '2': '.dzeroth.stories.v1.VoteStoryNodeRequest',
      '3': '.dzeroth.stories.v1.VoteStoryNodeResponse'
    },
    {
      '1': 'ReportStoryNode',
      '2': '.dzeroth.stories.v1.ReportStoryNodeRequest',
      '3': '.dzeroth.stories.v1.ReportStoryNodeResponse'
    },
  ],
};

@$core.Deprecated('Use storyServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    StoryServiceBase$messageJson = {
  '.dzeroth.stories.v1.GetStoryRequest': GetStoryRequest$json,
  '.dzeroth.stories.v1.GetStoryResponse': GetStoryResponse$json,
  '.dzeroth.stories.v1.Story': Story$json,
  '.dzeroth.stories.v1.StorySummary': StorySummary$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.stories.v1.StoryNode': StoryNode$json,
  '.dzeroth.stories.v1.AddStoryNodeRequest': AddStoryNodeRequest$json,
  '.dzeroth.stories.v1.AddStoryNodeResponse': AddStoryNodeResponse$json,
  '.dzeroth.stories.v1.VoteStoryNodeRequest': VoteStoryNodeRequest$json,
  '.dzeroth.stories.v1.VoteStoryNodeResponse': VoteStoryNodeResponse$json,
  '.dzeroth.stories.v1.ReportStoryNodeRequest': ReportStoryNodeRequest$json,
  '.dzeroth.stories.v1.ReportStoryNodeResponse': ReportStoryNodeResponse$json,
};

/// Descriptor for `StoryService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List storyServiceDescriptor = $convert.base64Decode(
    'CgxTdG9yeVNlcnZpY2USWgoIR2V0U3RvcnkSIy5kemVyb3RoLnN0b3JpZXMudjEuR2V0U3Rvcn'
    'lSZXF1ZXN0GiQuZHplcm90aC5zdG9yaWVzLnYxLkdldFN0b3J5UmVzcG9uc2UiA5ACARJhCgxB'
    'ZGRTdG9yeU5vZGUSJy5kemVyb3RoLnN0b3JpZXMudjEuQWRkU3RvcnlOb2RlUmVxdWVzdBooLm'
    'R6ZXJvdGguc3Rvcmllcy52MS5BZGRTdG9yeU5vZGVSZXNwb25zZRJkCg1Wb3RlU3RvcnlOb2Rl'
    'EiguZHplcm90aC5zdG9yaWVzLnYxLlZvdGVTdG9yeU5vZGVSZXF1ZXN0GikuZHplcm90aC5zdG'
    '9yaWVzLnYxLlZvdGVTdG9yeU5vZGVSZXNwb25zZRJqCg9SZXBvcnRTdG9yeU5vZGUSKi5kemVy'
    'b3RoLnN0b3JpZXMudjEuUmVwb3J0U3RvcnlOb2RlUmVxdWVzdBorLmR6ZXJvdGguc3Rvcmllcy'
    '52MS5SZXBvcnRTdG9yeU5vZGVSZXNwb25zZQ==');
