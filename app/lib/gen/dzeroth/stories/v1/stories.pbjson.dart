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

import '../../common/v1/common.pbjson.dart' as $1;

@$core.Deprecated('Use storyReasonDescriptor instead')
const StoryReason$json = {
  '1': 'StoryReason',
  '2': [
    {'1': 'STORY_REASON_UNSPECIFIED', '2': 0},
    {'1': 'STORY_REASON_MISSING_CONTEXT', '2': 1},
    {'1': 'STORY_REASON_OLD_CLIP', '2': 2},
    {'1': 'STORY_REASON_MISLEADING', '2': 3},
    {'1': 'STORY_REASON_EDITED_OR_AI', '2': 4},
    {'1': 'STORY_REASON_SCAM_OR_FAKE', '2': 5},
    {'1': 'STORY_REASON_LATER_UPDATE', '2': 6},
  ],
};

/// Descriptor for `StoryReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List storyReasonDescriptor = $convert.base64Decode(
    'CgtTdG9yeVJlYXNvbhIcChhTVE9SWV9SRUFTT05fVU5TUEVDSUZJRUQQABIgChxTVE9SWV9SRU'
    'FTT05fTUlTU0lOR19DT05URVhUEAESGQoVU1RPUllfUkVBU09OX09MRF9DTElQEAISGwoXU1RP'
    'UllfUkVBU09OX01JU0xFQURJTkcQAxIdChlTVE9SWV9SRUFTT05fRURJVEVEX09SX0FJEAQSHQ'
    'oZU1RPUllfUkVBU09OX1NDQU1fT1JfRkFLRRAFEh0KGVNUT1JZX1JFQVNPTl9MQVRFUl9VUERB'
    'VEUQBg==');

@$core.Deprecated('Use contributorTierDescriptor instead')
const ContributorTier$json = {
  '1': 'ContributorTier',
  '2': [
    {'1': 'CONTRIBUTOR_TIER_UNSPECIFIED', '2': 0},
    {'1': 'CONTRIBUTOR_TIER_CONTRIBUTOR', '2': 1},
    {'1': 'CONTRIBUTOR_TIER_CONTEXT_BUILDER', '2': 2},
    {'1': 'CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR', '2': 3},
  ],
};

/// Descriptor for `ContributorTier`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List contributorTierDescriptor = $convert.base64Decode(
    'Cg9Db250cmlidXRvclRpZXISIAocQ09OVFJJQlVUT1JfVElFUl9VTlNQRUNJRklFRBAAEiAKHE'
    'NPTlRSSUJVVE9SX1RJRVJfQ09OVFJJQlVUT1IQARIkCiBDT05UUklCVVRPUl9USUVSX0NPTlRF'
    'WFRfQlVJTERFUhACEigKJENPTlRSSUJVVE9SX1RJRVJfVFJVU1RFRF9DT05UUklCVVRPUhAD');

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

@$core.Deprecated('Use leadNoteDescriptor instead')
const LeadNote$json = {
  '1': 'LeadNote',
  '2': [
    {'1': 'node_id', '3': 1, '4': 1, '5': 9, '10': 'nodeId'},
    {'1': 'summary', '3': 2, '4': 1, '5': 9, '10': 'summary'},
    {'1': 'source_domain', '3': 3, '4': 1, '5': 9, '10': 'sourceDomain'},
    {
      '1': 'reason',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryReason',
      '10': 'reason'
    },
    {'1': 'answer_post_id', '3': 5, '4': 1, '5': 9, '10': 'answerPostId'},
  ],
};

/// Descriptor for `LeadNote`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List leadNoteDescriptor = $convert.base64Decode(
    'CghMZWFkTm90ZRIXCgdub2RlX2lkGAEgASgJUgZub2RlSWQSGAoHc3VtbWFyeRgCIAEoCVIHc3'
    'VtbWFyeRIjCg1zb3VyY2VfZG9tYWluGAMgASgJUgxzb3VyY2VEb21haW4SNwoGcmVhc29uGAQg'
    'ASgOMh8uZHplcm90aC5zdG9yaWVzLnYxLlN0b3J5UmVhc29uUgZyZWFzb24SJAoOYW5zd2VyX3'
    'Bvc3RfaWQYBSABKAlSDGFuc3dlclBvc3RJZA==');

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
    {
      '1': 'pending_node_count',
      '3': 7,
      '4': 1,
      '5': 5,
      '10': 'pendingNodeCount'
    },
    {
      '1': 'lead_note',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.LeadNote',
      '10': 'leadNote'
    },
  ],
};

/// Descriptor for `StorySummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List storySummaryDescriptor = $convert.base64Decode(
    'CgxTdG9yeVN1bW1hcnkSGQoIc3RvcnlfaWQYASABKAlSB3N0b3J5SWQSFAoFdGl0bGUYAiABKA'
    'lSBXRpdGxlEjcKBnN0YXR1cxgDIAEoDjIfLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVN0YXR1'
    'c1IGc3RhdHVzEjwKCnN0b3J5X3R5cGUYBCABKA4yHS5kemVyb3RoLnN0b3JpZXMudjEuU3Rvcn'
    'lUeXBlUglzdG9yeVR5cGUSMAoUcHVibGlzaGVkX25vZGVfY291bnQYBSABKAVSEnB1Ymxpc2hl'
    'ZE5vZGVDb3VudBIjCg1pc19taXNsZWFkaW5nGAYgASgIUgxpc01pc2xlYWRpbmcSLAoScGVuZG'
    'luZ19ub2RlX2NvdW50GAcgASgFUhBwZW5kaW5nTm9kZUNvdW50EjkKCWxlYWRfbm90ZRgIIAEo'
    'CzIcLmR6ZXJvdGguc3Rvcmllcy52MS5MZWFkTm90ZVIIbGVhZE5vdGU=');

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
    {
      '1': 'reason',
      '3': 14,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryReason',
      '10': 'reason'
    },
    {
      '1': 'author',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'author'
    },
    {
      '1': 'author_tier',
      '3': 16,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.ContributorTier',
      '10': 'authorTier'
    },
    {'1': 'answer_post_id', '3': 17, '4': 1, '5': 9, '10': 'answerPostId'},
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
    'chIjCg1zb3VyY2VfZG9tYWluGA0gASgJUgxzb3VyY2VEb21haW4SNwoGcmVhc29uGA4gASgOMh'
    '8uZHplcm90aC5zdG9yaWVzLnYxLlN0b3J5UmVhc29uUgZyZWFzb24SOQoGYXV0aG9yGA8gASgL'
    'MiEuZHplcm90aC5jb21tb24udjEuQXV0aG9yU25hcHNob3RSBmF1dGhvchJECgthdXRob3JfdG'
    'llchgQIAEoDjIjLmR6ZXJvdGguc3Rvcmllcy52MS5Db250cmlidXRvclRpZXJSCmF1dGhvclRp'
    'ZXISJAoOYW5zd2VyX3Bvc3RfaWQYESABKAlSDGFuc3dlclBvc3RJZA==');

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
    {
      '1': 'reason',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.StoryReason',
      '10': 'reason'
    },
    {'1': 'show_author', '3': 10, '4': 1, '5': 8, '10': 'showAuthor'},
  ],
};

/// Descriptor for `AddStoryNodeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addStoryNodeRequestDescriptor = $convert.base64Decode(
    'ChNBZGRTdG9yeU5vZGVSZXF1ZXN0EhcKB3Bvc3RfaWQYASABKAlSBnBvc3RJZBIZCghzdG9yeV'
    '9pZBgCIAEoCVIHc3RvcnlJZBIUCgV0aXRsZRgDIAEoCVIFdGl0bGUSPAoKc3RvcnlfdHlwZRgE'
    'IAEoDjIdLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVR5cGVSCXN0b3J5VHlwZRI0CgVwaGFzZR'
    'gFIAEoDjIeLmR6ZXJvdGguc3Rvcmllcy52MS5TdG9yeVBoYXNlUgVwaGFzZRIYCgdzdW1tYXJ5'
    'GAYgASgJUgdzdW1tYXJ5Eh0KCnNvdXJjZV91cmwYByABKAlSCXNvdXJjZVVybBInCg9pZGVtcG'
    '90ZW5jeV9rZXkYCCABKAlSDmlkZW1wb3RlbmN5S2V5EjcKBnJlYXNvbhgJIAEoDjIfLmR6ZXJv'
    'dGguc3Rvcmllcy52MS5TdG9yeVJlYXNvblIGcmVhc29uEh8KC3Nob3dfYXV0aG9yGAogASgIUg'
    'pzaG93QXV0aG9y');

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

@$core.Deprecated('Use getContributorStatsRequestDescriptor instead')
const GetContributorStatsRequest$json = {
  '1': 'GetContributorStatsRequest',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'userId'},
  ],
};

/// Descriptor for `GetContributorStatsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getContributorStatsRequestDescriptor =
    $convert.base64Decode(
        'ChpHZXRDb250cmlidXRvclN0YXRzUmVxdWVzdBIdCgd1c2VyX2lkGAEgASgJQgTo4BgBUgZ1c2'
        'VySWQ=');

@$core.Deprecated('Use getContributorStatsResponseDescriptor instead')
const GetContributorStatsResponse$json = {
  '1': 'GetContributorStatsResponse',
  '2': [
    {
      '1': 'stats',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.ContributorStats',
      '10': 'stats'
    },
  ],
};

/// Descriptor for `GetContributorStatsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getContributorStatsResponseDescriptor =
    $convert.base64Decode(
        'ChtHZXRDb250cmlidXRvclN0YXRzUmVzcG9uc2USOgoFc3RhdHMYASABKAsyJC5kemVyb3RoLn'
        'N0b3JpZXMudjEuQ29udHJpYnV0b3JTdGF0c1IFc3RhdHM=');

@$core.Deprecated('Use contributorStatsDescriptor instead')
const ContributorStats$json = {
  '1': 'ContributorStats',
  '2': [
    {'1': 'helpful_count', '3': 1, '4': 1, '5': 5, '10': 'helpfulCount'},
    {'1': 'rated_count', '3': 2, '4': 1, '5': 5, '10': 'ratedCount'},
    {
      '1': 'accuracy_percent',
      '3': 3,
      '4': 1,
      '5': 5,
      '9': 0,
      '10': 'accuracyPercent',
      '17': true
    },
    {'1': 'context_points', '3': 4, '4': 1, '5': 3, '10': 'contextPoints'},
    {'1': 'people_helped', '3': 5, '4': 1, '5': 3, '10': 'peopleHelped'},
    {
      '1': 'tier',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.ContributorTier',
      '10': 'tier'
    },
    {
      '1': 'next_tier',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.stories.v1.ContributorTier',
      '10': 'nextTier'
    },
    {
      '1': 'next_tier_helpful_count',
      '3': 8,
      '4': 1,
      '5': 5,
      '10': 'nextTierHelpfulCount'
    },
    {
      '1': 'next_tier_accuracy_percent',
      '3': 9,
      '4': 1,
      '5': 5,
      '10': 'nextTierAccuracyPercent'
    },
    {'1': 'tier_paused', '3': 10, '4': 1, '5': 8, '10': 'tierPaused'},
    {'1': 'has_notes', '3': 11, '4': 1, '5': 8, '10': 'hasNotes'},
  ],
  '8': [
    {'1': '_accuracy_percent'},
  ],
};

/// Descriptor for `ContributorStats`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List contributorStatsDescriptor = $convert.base64Decode(
    'ChBDb250cmlidXRvclN0YXRzEiMKDWhlbHBmdWxfY291bnQYASABKAVSDGhlbHBmdWxDb3VudB'
    'IfCgtyYXRlZF9jb3VudBgCIAEoBVIKcmF0ZWRDb3VudBIuChBhY2N1cmFjeV9wZXJjZW50GAMg'
    'ASgFSABSD2FjY3VyYWN5UGVyY2VudIgBARIlCg5jb250ZXh0X3BvaW50cxgEIAEoA1INY29udG'
    'V4dFBvaW50cxIjCg1wZW9wbGVfaGVscGVkGAUgASgDUgxwZW9wbGVIZWxwZWQSNwoEdGllchgG'
    'IAEoDjIjLmR6ZXJvdGguc3Rvcmllcy52MS5Db250cmlidXRvclRpZXJSBHRpZXISQAoJbmV4dF'
    '90aWVyGAcgASgOMiMuZHplcm90aC5zdG9yaWVzLnYxLkNvbnRyaWJ1dG9yVGllclIIbmV4dFRp'
    'ZXISNQoXbmV4dF90aWVyX2hlbHBmdWxfY291bnQYCCABKAVSFG5leHRUaWVySGVscGZ1bENvdW'
    '50EjsKGm5leHRfdGllcl9hY2N1cmFjeV9wZXJjZW50GAkgASgFUhduZXh0VGllckFjY3VyYWN5'
    'UGVyY2VudBIfCgt0aWVyX3BhdXNlZBgKIAEoCFIKdGllclBhdXNlZBIbCgloYXNfbm90ZXMYCy'
    'ABKAhSCGhhc05vdGVzQhMKEV9hY2N1cmFjeV9wZXJjZW50');

@$core.Deprecated('Use listMyStoryNodesRequestDescriptor instead')
const ListMyStoryNodesRequest$json = {
  '1': 'ListMyStoryNodesRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListMyStoryNodesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMyStoryNodesRequestDescriptor =
    $convert.base64Decode(
        'ChdMaXN0TXlTdG9yeU5vZGVzUmVxdWVzdBIbCglwYWdlX3NpemUYASABKAVSCHBhZ2VTaXplEh'
        '0KCnBhZ2VfdG9rZW4YAiABKAlSCXBhZ2VUb2tlbg==');

@$core.Deprecated('Use myStoryNodeDescriptor instead')
const MyStoryNode$json = {
  '1': 'MyStoryNode',
  '2': [
    {
      '1': 'node',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'node'
    },
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'context_points', '3': 3, '4': 1, '5': 5, '10': 'contextPoints'},
    {'1': 'shows_author', '3': 4, '4': 1, '5': 8, '10': 'showsAuthor'},
  ],
};

/// Descriptor for `MyStoryNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List myStoryNodeDescriptor = $convert.base64Decode(
    'CgtNeVN0b3J5Tm9kZRIxCgRub2RlGAEgASgLMh0uZHplcm90aC5zdG9yaWVzLnYxLlN0b3J5Tm'
    '9kZVIEbm9kZRIXCgdwb3N0X2lkGAIgASgJUgZwb3N0SWQSJQoOY29udGV4dF9wb2ludHMYAyAB'
    'KAVSDWNvbnRleHRQb2ludHMSIQoMc2hvd3NfYXV0aG9yGAQgASgIUgtzaG93c0F1dGhvcg==');

@$core.Deprecated('Use listMyStoryNodesResponseDescriptor instead')
const ListMyStoryNodesResponse$json = {
  '1': 'ListMyStoryNodesResponse',
  '2': [
    {
      '1': 'nodes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.stories.v1.MyStoryNode',
      '10': 'nodes'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListMyStoryNodesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMyStoryNodesResponseDescriptor = $convert.base64Decode(
    'ChhMaXN0TXlTdG9yeU5vZGVzUmVzcG9uc2USNQoFbm9kZXMYASADKAsyHy5kemVyb3RoLnN0b3'
    'JpZXMudjEuTXlTdG9yeU5vZGVSBW5vZGVzEiYKD25leHRfcGFnZV90b2tlbhgCIAEoCVINbmV4'
    'dFBhZ2VUb2tlbg==');

@$core.Deprecated('Use recordStoryReadRequestDescriptor instead')
const RecordStoryReadRequest$json = {
  '1': 'RecordStoryReadRequest',
  '2': [
    {'1': 'story_id', '3': 1, '4': 1, '5': 9, '10': 'storyId'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `RecordStoryReadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List recordStoryReadRequestDescriptor =
    $convert.base64Decode(
        'ChZSZWNvcmRTdG9yeVJlYWRSZXF1ZXN0EhkKCHN0b3J5X2lkGAEgASgJUgdzdG9yeUlkEhcKB3'
        'Bvc3RfaWQYAiABKAlSBnBvc3RJZA==');

@$core.Deprecated('Use recordStoryReadResponseDescriptor instead')
const RecordStoryReadResponse$json = {
  '1': 'RecordStoryReadResponse',
};

/// Descriptor for `RecordStoryReadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List recordStoryReadResponseDescriptor =
    $convert.base64Decode('ChdSZWNvcmRTdG9yeVJlYWRSZXNwb25zZQ==');

@$core.Deprecated('Use listNotesToRateRequestDescriptor instead')
const ListNotesToRateRequest$json = {
  '1': 'ListNotesToRateRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListNotesToRateRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listNotesToRateRequestDescriptor =
    $convert.base64Decode(
        'ChZMaXN0Tm90ZXNUb1JhdGVSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZVNpemUSHQ'
        'oKcGFnZV90b2tlbhgCIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use noteToRateDescriptor instead')
const NoteToRate$json = {
  '1': 'NoteToRate',
  '2': [
    {
      '1': 'node',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.stories.v1.StoryNode',
      '10': 'node'
    },
    {'1': 'story_id', '3': 2, '4': 1, '5': 9, '10': 'storyId'},
    {'1': 'post_id', '3': 3, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'post_author',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'postAuthor'
    },
    {'1': 'post_text', '3': 5, '4': 1, '5': 9, '10': 'postText'},
    {'1': 'post_media_count', '3': 6, '4': 1, '5': 5, '10': 'postMediaCount'},
  ],
};

/// Descriptor for `NoteToRate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List noteToRateDescriptor = $convert.base64Decode(
    'CgpOb3RlVG9SYXRlEjEKBG5vZGUYASABKAsyHS5kemVyb3RoLnN0b3JpZXMudjEuU3RvcnlOb2'
    'RlUgRub2RlEhkKCHN0b3J5X2lkGAIgASgJUgdzdG9yeUlkEhcKB3Bvc3RfaWQYAyABKAlSBnBv'
    'c3RJZBJCCgtwb3N0X2F1dGhvchgEIAEoCzIhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvclNuYX'
    'BzaG90Ugpwb3N0QXV0aG9yEhsKCXBvc3RfdGV4dBgFIAEoCVIIcG9zdFRleHQSKAoQcG9zdF9t'
    'ZWRpYV9jb3VudBgGIAEoBVIOcG9zdE1lZGlhQ291bnQ=');

@$core.Deprecated('Use listNotesToRateResponseDescriptor instead')
const ListNotesToRateResponse$json = {
  '1': 'ListNotesToRateResponse',
  '2': [
    {
      '1': 'notes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.stories.v1.NoteToRate',
      '10': 'notes'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListNotesToRateResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listNotesToRateResponseDescriptor = $convert.base64Decode(
    'ChdMaXN0Tm90ZXNUb1JhdGVSZXNwb25zZRI0CgVub3RlcxgBIAMoCzIeLmR6ZXJvdGguc3Rvcm'
    'llcy52MS5Ob3RlVG9SYXRlUgVub3RlcxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQ'
    'YWdlVG9rZW4=');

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
    {
      '1': 'GetContributorStats',
      '2': '.dzeroth.stories.v1.GetContributorStatsRequest',
      '3': '.dzeroth.stories.v1.GetContributorStatsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListMyStoryNodes',
      '2': '.dzeroth.stories.v1.ListMyStoryNodesRequest',
      '3': '.dzeroth.stories.v1.ListMyStoryNodesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'RecordStoryRead',
      '2': '.dzeroth.stories.v1.RecordStoryReadRequest',
      '3': '.dzeroth.stories.v1.RecordStoryReadResponse'
    },
    {
      '1': 'ListNotesToRate',
      '2': '.dzeroth.stories.v1.ListNotesToRateRequest',
      '3': '.dzeroth.stories.v1.ListNotesToRateResponse',
      '4': {'34': 1},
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
  '.dzeroth.stories.v1.LeadNote': LeadNote$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.stories.v1.StoryNode': StoryNode$json,
  '.dzeroth.common.v1.AuthorSnapshot': $1.AuthorSnapshot$json,
  '.dzeroth.stories.v1.AddStoryNodeRequest': AddStoryNodeRequest$json,
  '.dzeroth.stories.v1.AddStoryNodeResponse': AddStoryNodeResponse$json,
  '.dzeroth.stories.v1.VoteStoryNodeRequest': VoteStoryNodeRequest$json,
  '.dzeroth.stories.v1.VoteStoryNodeResponse': VoteStoryNodeResponse$json,
  '.dzeroth.stories.v1.ReportStoryNodeRequest': ReportStoryNodeRequest$json,
  '.dzeroth.stories.v1.ReportStoryNodeResponse': ReportStoryNodeResponse$json,
  '.dzeroth.stories.v1.GetContributorStatsRequest':
      GetContributorStatsRequest$json,
  '.dzeroth.stories.v1.GetContributorStatsResponse':
      GetContributorStatsResponse$json,
  '.dzeroth.stories.v1.ContributorStats': ContributorStats$json,
  '.dzeroth.stories.v1.ListMyStoryNodesRequest': ListMyStoryNodesRequest$json,
  '.dzeroth.stories.v1.ListMyStoryNodesResponse': ListMyStoryNodesResponse$json,
  '.dzeroth.stories.v1.MyStoryNode': MyStoryNode$json,
  '.dzeroth.stories.v1.RecordStoryReadRequest': RecordStoryReadRequest$json,
  '.dzeroth.stories.v1.RecordStoryReadResponse': RecordStoryReadResponse$json,
  '.dzeroth.stories.v1.ListNotesToRateRequest': ListNotesToRateRequest$json,
  '.dzeroth.stories.v1.ListNotesToRateResponse': ListNotesToRateResponse$json,
  '.dzeroth.stories.v1.NoteToRate': NoteToRate$json,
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
    '52MS5SZXBvcnRTdG9yeU5vZGVSZXNwb25zZRJ7ChNHZXRDb250cmlidXRvclN0YXRzEi4uZHpl'
    'cm90aC5zdG9yaWVzLnYxLkdldENvbnRyaWJ1dG9yU3RhdHNSZXF1ZXN0Gi8uZHplcm90aC5zdG'
    '9yaWVzLnYxLkdldENvbnRyaWJ1dG9yU3RhdHNSZXNwb25zZSIDkAIBEnIKEExpc3RNeVN0b3J5'
    'Tm9kZXMSKy5kemVyb3RoLnN0b3JpZXMudjEuTGlzdE15U3RvcnlOb2Rlc1JlcXVlc3QaLC5kem'
    'Vyb3RoLnN0b3JpZXMudjEuTGlzdE15U3RvcnlOb2Rlc1Jlc3BvbnNlIgOQAgESagoPUmVjb3Jk'
    'U3RvcnlSZWFkEiouZHplcm90aC5zdG9yaWVzLnYxLlJlY29yZFN0b3J5UmVhZFJlcXVlc3QaKy'
    '5kemVyb3RoLnN0b3JpZXMudjEuUmVjb3JkU3RvcnlSZWFkUmVzcG9uc2USbwoPTGlzdE5vdGVz'
    'VG9SYXRlEiouZHplcm90aC5zdG9yaWVzLnYxLkxpc3ROb3Rlc1RvUmF0ZVJlcXVlc3QaKy5kem'
    'Vyb3RoLnN0b3JpZXMudjEuTGlzdE5vdGVzVG9SYXRlUmVzcG9uc2UiA5ACAQ==');
