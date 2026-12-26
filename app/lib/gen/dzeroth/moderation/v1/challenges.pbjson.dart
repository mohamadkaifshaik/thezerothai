// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/challenges.proto.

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

@$core.Deprecated('Use challengeStatusDescriptor instead')
const ChallengeStatus$json = {
  '1': 'ChallengeStatus',
  '2': [
    {'1': 'CHALLENGE_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'CHALLENGE_STATUS_OPEN', '2': 1},
    {'1': 'CHALLENGE_STATUS_UPHELD', '2': 2},
    {'1': 'CHALLENGE_STATUS_REJECTED', '2': 3},
    {'1': 'CHALLENGE_STATUS_WITHDRAWN', '2': 4},
  ],
};

/// Descriptor for `ChallengeStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List challengeStatusDescriptor = $convert.base64Decode(
    'Cg9DaGFsbGVuZ2VTdGF0dXMSIAocQ0hBTExFTkdFX1NUQVRVU19VTlNQRUNJRklFRBAAEhkKFU'
    'NIQUxMRU5HRV9TVEFUVVNfT1BFThABEhsKF0NIQUxMRU5HRV9TVEFUVVNfVVBIRUxEEAISHQoZ'
    'Q0hBTExFTkdFX1NUQVRVU19SRUpFQ1RFRBADEh4KGkNIQUxMRU5HRV9TVEFUVVNfV0lUSERSQV'
    'dOEAQ=');

@$core.Deprecated('Use challengeStageDescriptor instead')
const ChallengeStage$json = {
  '1': 'ChallengeStage',
  '2': [
    {'1': 'CHALLENGE_STAGE_UNSPECIFIED', '2': 0},
    {'1': 'CHALLENGE_STAGE_AUTHOR_RESPONSE', '2': 1},
    {'1': 'CHALLENGE_STAGE_PEER_VALIDATION', '2': 2},
    {'1': 'CHALLENGE_STAGE_OPERATOR_REVIEW', '2': 3},
    {'1': 'CHALLENGE_STAGE_CLOSED', '2': 4},
  ],
};

/// Descriptor for `ChallengeStage`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List challengeStageDescriptor = $convert.base64Decode(
    'Cg5DaGFsbGVuZ2VTdGFnZRIfChtDSEFMTEVOR0VfU1RBR0VfVU5TUEVDSUZJRUQQABIjCh9DSE'
    'FMTEVOR0VfU1RBR0VfQVVUSE9SX1JFU1BPTlNFEAESIwofQ0hBTExFTkdFX1NUQUdFX1BFRVJf'
    'VkFMSURBVElPThACEiMKH0NIQUxMRU5HRV9TVEFHRV9PUEVSQVRPUl9SRVZJRVcQAxIaChZDSE'
    'FMTEVOR0VfU1RBR0VfQ0xPU0VEEAQ=');

@$core.Deprecated('Use challengeVoteValueDescriptor instead')
const ChallengeVoteValue$json = {
  '1': 'ChallengeVoteValue',
  '2': [
    {'1': 'CHALLENGE_VOTE_VALUE_UNSPECIFIED', '2': 0},
    {'1': 'CHALLENGE_VOTE_VALUE_UPHOLD', '2': 1},
    {'1': 'CHALLENGE_VOTE_VALUE_REJECT', '2': 2},
  ],
};

/// Descriptor for `ChallengeVoteValue`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List challengeVoteValueDescriptor = $convert.base64Decode(
    'ChJDaGFsbGVuZ2VWb3RlVmFsdWUSJAogQ0hBTExFTkdFX1ZPVEVfVkFMVUVfVU5TUEVDSUZJRU'
    'QQABIfChtDSEFMTEVOR0VfVk9URV9WQUxVRV9VUEhPTEQQARIfChtDSEFMTEVOR0VfVk9URV9W'
    'QUxVRV9SRUpFQ1QQAg==');

@$core.Deprecated('Use modLogKindDescriptor instead')
const ModLogKind$json = {
  '1': 'ModLogKind',
  '2': [
    {'1': 'MOD_LOG_KIND_UNSPECIFIED', '2': 0},
    {'1': 'MOD_LOG_KIND_LABEL_SET', '2': 1},
    {'1': 'MOD_LOG_KIND_CHALLENGE_OPENED', '2': 2},
    {'1': 'MOD_LOG_KIND_CHALLENGE_RESOLVED', '2': 3},
    {'1': 'MOD_LOG_KIND_LOCKDOWN', '2': 4},
    {'1': 'MOD_LOG_KIND_TAKEDOWN', '2': 5},
    {'1': 'MOD_LOG_KIND_RESTORED', '2': 6},
    {'1': 'MOD_LOG_KIND_AUTHOR_REPLIED', '2': 7},
  ],
};

/// Descriptor for `ModLogKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List modLogKindDescriptor = $convert.base64Decode(
    'CgpNb2RMb2dLaW5kEhwKGE1PRF9MT0dfS0lORF9VTlNQRUNJRklFRBAAEhoKFk1PRF9MT0dfS0'
    'lORF9MQUJFTF9TRVQQARIhCh1NT0RfTE9HX0tJTkRfQ0hBTExFTkdFX09QRU5FRBACEiMKH01P'
    'RF9MT0dfS0lORF9DSEFMTEVOR0VfUkVTT0xWRUQQAxIZChVNT0RfTE9HX0tJTkRfTE9DS0RPV0'
    '4QBBIZChVNT0RfTE9HX0tJTkRfVEFLRURPV04QBRIZChVNT0RfTE9HX0tJTkRfUkVTVE9SRUQQ'
    'BhIfChtNT0RfTE9HX0tJTkRfQVVUSE9SX1JFUExJRUQQBw==');

@$core.Deprecated('Use modLogDeciderDescriptor instead')
const ModLogDecider$json = {
  '1': 'ModLogDecider',
  '2': [
    {'1': 'MOD_LOG_DECIDER_UNSPECIFIED', '2': 0},
    {'1': 'MOD_LOG_DECIDER_AUTHOR', '2': 1},
    {'1': 'MOD_LOG_DECIDER_READERS', '2': 2},
    {'1': 'MOD_LOG_DECIDER_MODERATOR', '2': 3},
  ],
};

/// Descriptor for `ModLogDecider`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List modLogDeciderDescriptor = $convert.base64Decode(
    'Cg1Nb2RMb2dEZWNpZGVyEh8KG01PRF9MT0dfREVDSURFUl9VTlNQRUNJRklFRBAAEhoKFk1PRF'
    '9MT0dfREVDSURFUl9BVVRIT1IQARIbChdNT0RfTE9HX0RFQ0lERVJfUkVBREVSUxACEh0KGU1P'
    'RF9MT0dfREVDSURFUl9NT0RFUkFUT1IQAw==');

@$core.Deprecated('Use challengeDescriptor instead')
const Challenge$json = {
  '1': 'Challenge',
  '2': [
    {'1': 'challenge_id', '3': 1, '4': 1, '5': 9, '10': 'challengeId'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'current_label',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.posts.v1.ContentLabel',
      '10': 'currentLabel'
    },
    {
      '1': 'proposed_label',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.posts.v1.ContentLabel',
      '10': 'proposedLabel'
    },
    {'1': 'evidence_links', '3': 5, '4': 3, '5': 9, '10': 'evidenceLinks'},
    {
      '1': 'status',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ChallengeStatus',
      '10': 'status'
    },
    {
      '1': 'stage',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ChallengeStage',
      '10': 'stage'
    },
    {'1': 'author_response', '3': 8, '4': 1, '5': 9, '10': 'authorResponse'},
    {'1': 'uphold_votes', '3': 9, '4': 1, '5': 5, '10': 'upholdVotes'},
    {'1': 'reject_votes', '3': 10, '4': 1, '5': 5, '10': 'rejectVotes'},
    {
      '1': 'created_at',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'updated_at',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
  ],
};

/// Descriptor for `Challenge`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List challengeDescriptor = $convert.base64Decode(
    'CglDaGFsbGVuZ2USIQoMY2hhbGxlbmdlX2lkGAEgASgJUgtjaGFsbGVuZ2VJZBIXCgdwb3N0X2'
    'lkGAIgASgJUgZwb3N0SWQSQwoNY3VycmVudF9sYWJlbBgDIAEoDjIeLmR6ZXJvdGgucG9zdHMu'
    'djEuQ29udGVudExhYmVsUgxjdXJyZW50TGFiZWwSRQoOcHJvcG9zZWRfbGFiZWwYBCABKA4yHi'
    '5kemVyb3RoLnBvc3RzLnYxLkNvbnRlbnRMYWJlbFINcHJvcG9zZWRMYWJlbBIlCg5ldmlkZW5j'
    'ZV9saW5rcxgFIAMoCVINZXZpZGVuY2VMaW5rcxI+CgZzdGF0dXMYBiABKA4yJi5kemVyb3RoLm'
    '1vZGVyYXRpb24udjEuQ2hhbGxlbmdlU3RhdHVzUgZzdGF0dXMSOwoFc3RhZ2UYByABKA4yJS5k'
    'emVyb3RoLm1vZGVyYXRpb24udjEuQ2hhbGxlbmdlU3RhZ2VSBXN0YWdlEicKD2F1dGhvcl9yZX'
    'Nwb25zZRgIIAEoCVIOYXV0aG9yUmVzcG9uc2USIQoMdXBob2xkX3ZvdGVzGAkgASgFUgt1cGhv'
    'bGRWb3RlcxIhCgxyZWplY3Rfdm90ZXMYCiABKAVSC3JlamVjdFZvdGVzEjkKCmNyZWF0ZWRfYX'
    'QYCyABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQSOQoKdXBkYXRl'
    'ZF9hdBgMIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCXVwZGF0ZWRBdA==');

@$core.Deprecated('Use modLogEntryDescriptor instead')
const ModLogEntry$json = {
  '1': 'ModLogEntry',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ModLogKind',
      '10': 'kind'
    },
    {'1': 'summary', '3': 3, '4': 1, '5': 9, '10': 'summary'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'label',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.posts.v1.ContentLabel',
      '10': 'label'
    },
    {'1': 'label_changed', '3': 6, '4': 1, '5': 8, '10': 'labelChanged'},
    {
      '1': 'decided_by',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ModLogDecider',
      '10': 'decidedBy'
    },
    {'1': 'uphold_votes', '3': 8, '4': 1, '5': 5, '10': 'upholdVotes'},
    {'1': 'reject_votes', '3': 9, '4': 1, '5': 5, '10': 'rejectVotes'},
    {'1': 'text', '3': 10, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `ModLogEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List modLogEntryDescriptor = $convert.base64Decode(
    'CgtNb2RMb2dFbnRyeRIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZBI1CgRraW5kGAIgASgOMi'
    'EuZHplcm90aC5tb2RlcmF0aW9uLnYxLk1vZExvZ0tpbmRSBGtpbmQSGAoHc3VtbWFyeRgDIAEo'
    'CVIHc3VtbWFyeRI5CgpjcmVhdGVkX2F0GAQgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdG'
    'FtcFIJY3JlYXRlZEF0EjQKBWxhYmVsGAUgASgOMh4uZHplcm90aC5wb3N0cy52MS5Db250ZW50'
    'TGFiZWxSBWxhYmVsEiMKDWxhYmVsX2NoYW5nZWQYBiABKAhSDGxhYmVsQ2hhbmdlZBJDCgpkZW'
    'NpZGVkX2J5GAcgASgOMiQuZHplcm90aC5tb2RlcmF0aW9uLnYxLk1vZExvZ0RlY2lkZXJSCWRl'
    'Y2lkZWRCeRIhCgx1cGhvbGRfdm90ZXMYCCABKAVSC3VwaG9sZFZvdGVzEiEKDHJlamVjdF92b3'
    'RlcxgJIAEoBVILcmVqZWN0Vm90ZXMSEgoEdGV4dBgKIAEoCVIEdGV4dA==');

@$core.Deprecated('Use createChallengeRequestDescriptor instead')
const CreateChallengeRequest$json = {
  '1': 'CreateChallengeRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'proposed_label',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.posts.v1.ContentLabel',
      '10': 'proposedLabel'
    },
    {'1': 'evidence_links', '3': 4, '4': 3, '5': 9, '10': 'evidenceLinks'},
  ],
};

/// Descriptor for `CreateChallengeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createChallengeRequestDescriptor = $convert.base64Decode(
    'ChZDcmVhdGVDaGFsbGVuZ2VSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSFwoHcG9zdF9pZBgCIAEoCVIGcG9zdElkEkUKDnByb3Bvc2VkX2xhYmVsGAMg'
    'ASgOMh4uZHplcm90aC5wb3N0cy52MS5Db250ZW50TGFiZWxSDXByb3Bvc2VkTGFiZWwSJQoOZX'
    'ZpZGVuY2VfbGlua3MYBCADKAlSDWV2aWRlbmNlTGlua3M=');

@$core.Deprecated('Use createChallengeResponseDescriptor instead')
const CreateChallengeResponse$json = {
  '1': 'CreateChallengeResponse',
  '2': [
    {
      '1': 'challenge',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Challenge',
      '10': 'challenge'
    },
  ],
};

/// Descriptor for `CreateChallengeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createChallengeResponseDescriptor =
    $convert.base64Decode(
        'ChdDcmVhdGVDaGFsbGVuZ2VSZXNwb25zZRI+CgljaGFsbGVuZ2UYASABKAsyIC5kemVyb3RoLm'
        '1vZGVyYXRpb24udjEuQ2hhbGxlbmdlUgljaGFsbGVuZ2U=');

@$core.Deprecated('Use respondToChallengeRequestDescriptor instead')
const RespondToChallengeRequest$json = {
  '1': 'RespondToChallengeRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'challenge_id', '3': 2, '4': 1, '5': 9, '10': 'challengeId'},
    {
      '1': 'accept_proposed_label',
      '3': 3,
      '4': 1,
      '5': 8,
      '10': 'acceptProposedLabel'
    },
    {'1': 'response_note', '3': 4, '4': 1, '5': 9, '10': 'responseNote'},
  ],
};

/// Descriptor for `RespondToChallengeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List respondToChallengeRequestDescriptor = $convert.base64Decode(
    'ChlSZXNwb25kVG9DaGFsbGVuZ2VSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSIQoMY2hhbGxlbmdlX2lkGAIgASgJUgtjaGFsbGVuZ2VJZBIyChVhY2Nl'
    'cHRfcHJvcG9zZWRfbGFiZWwYAyABKAhSE2FjY2VwdFByb3Bvc2VkTGFiZWwSIwoNcmVzcG9uc2'
    'Vfbm90ZRgEIAEoCVIMcmVzcG9uc2VOb3Rl');

@$core.Deprecated('Use respondToChallengeResponseDescriptor instead')
const RespondToChallengeResponse$json = {
  '1': 'RespondToChallengeResponse',
  '2': [
    {
      '1': 'challenge',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Challenge',
      '10': 'challenge'
    },
  ],
};

/// Descriptor for `RespondToChallengeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List respondToChallengeResponseDescriptor =
    $convert.base64Decode(
        'ChpSZXNwb25kVG9DaGFsbGVuZ2VSZXNwb25zZRI+CgljaGFsbGVuZ2UYASABKAsyIC5kemVyb3'
        'RoLm1vZGVyYXRpb24udjEuQ2hhbGxlbmdlUgljaGFsbGVuZ2U=');

@$core.Deprecated('Use voteChallengeRequestDescriptor instead')
const VoteChallengeRequest$json = {
  '1': 'VoteChallengeRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'challenge_id', '3': 2, '4': 1, '5': 9, '10': 'challengeId'},
    {
      '1': 'vote',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ChallengeVoteValue',
      '10': 'vote'
    },
  ],
};

/// Descriptor for `VoteChallengeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteChallengeRequestDescriptor = $convert.base64Decode(
    'ChRWb3RlQ2hhbGxlbmdlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EiEKDGNoYWxsZW5nZV9pZBgCIAEoCVILY2hhbGxlbmdlSWQSPQoEdm90ZRgDIAEo'
    'DjIpLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5DaGFsbGVuZ2VWb3RlVmFsdWVSBHZvdGU=');

@$core.Deprecated('Use voteChallengeResponseDescriptor instead')
const VoteChallengeResponse$json = {
  '1': 'VoteChallengeResponse',
  '2': [
    {
      '1': 'challenge',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Challenge',
      '10': 'challenge'
    },
  ],
};

/// Descriptor for `VoteChallengeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteChallengeResponseDescriptor = $convert.base64Decode(
    'ChVWb3RlQ2hhbGxlbmdlUmVzcG9uc2USPgoJY2hhbGxlbmdlGAEgASgLMiAuZHplcm90aC5tb2'
    'RlcmF0aW9uLnYxLkNoYWxsZW5nZVIJY2hhbGxlbmdl');

@$core.Deprecated('Use getPostModLogRequestDescriptor instead')
const GetPostModLogRequest$json = {
  '1': 'GetPostModLogRequest',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `GetPostModLogRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPostModLogRequestDescriptor = $convert.base64Decode(
    'ChRHZXRQb3N0TW9kTG9nUmVxdWVzdBIXCgdwb3N0X2lkGAEgASgJUgZwb3N0SWQSGwoJcGFnZV'
    '9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use getPostModLogResponseDescriptor instead')
const GetPostModLogResponse$json = {
  '1': 'GetPostModLogResponse',
  '2': [
    {
      '1': 'entries',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModLogEntry',
      '10': 'entries'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'active_challenge',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Challenge',
      '10': 'activeChallenge'
    },
  ],
};

/// Descriptor for `GetPostModLogResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPostModLogResponseDescriptor = $convert.base64Decode(
    'ChVHZXRQb3N0TW9kTG9nUmVzcG9uc2USPAoHZW50cmllcxgBIAMoCzIiLmR6ZXJvdGgubW9kZX'
    'JhdGlvbi52MS5Nb2RMb2dFbnRyeVIHZW50cmllcxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlS'
    'DW5leHRQYWdlVG9rZW4SSwoQYWN0aXZlX2NoYWxsZW5nZRgDIAEoCzIgLmR6ZXJvdGgubW9kZX'
    'JhdGlvbi52MS5DaGFsbGVuZ2VSD2FjdGl2ZUNoYWxsZW5nZQ==');

@$core.Deprecated('Use listPendingChallengesRequestDescriptor instead')
const ListPendingChallengesRequest$json = {
  '1': 'ListPendingChallengesRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
  ],
};

/// Descriptor for `ListPendingChallengesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPendingChallengesRequestDescriptor =
    $convert.base64Decode(
        'ChxMaXN0UGVuZGluZ0NoYWxsZW5nZXNSZXF1ZXN0EhsKCXBhZ2Vfc2l6ZRgBIAEoBVIIcGFnZV'
        'NpemU=');

@$core.Deprecated('Use listPendingChallengesResponseDescriptor instead')
const ListPendingChallengesResponse$json = {
  '1': 'ListPendingChallengesResponse',
  '2': [
    {
      '1': 'challenges',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Challenge',
      '10': 'challenges'
    },
  ],
};

/// Descriptor for `ListPendingChallengesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPendingChallengesResponseDescriptor =
    $convert.base64Decode(
        'Ch1MaXN0UGVuZGluZ0NoYWxsZW5nZXNSZXNwb25zZRJACgpjaGFsbGVuZ2VzGAEgAygLMiAuZH'
        'plcm90aC5tb2RlcmF0aW9uLnYxLkNoYWxsZW5nZVIKY2hhbGxlbmdlcw==');

const $core.Map<$core.String, $core.dynamic> ChallengeServiceBase$json = {
  '1': 'ChallengeService',
  '2': [
    {
      '1': 'CreateChallenge',
      '2': '.dzeroth.moderation.v1.CreateChallengeRequest',
      '3': '.dzeroth.moderation.v1.CreateChallengeResponse'
    },
    {
      '1': 'RespondToChallenge',
      '2': '.dzeroth.moderation.v1.RespondToChallengeRequest',
      '3': '.dzeroth.moderation.v1.RespondToChallengeResponse'
    },
    {
      '1': 'VoteChallenge',
      '2': '.dzeroth.moderation.v1.VoteChallengeRequest',
      '3': '.dzeroth.moderation.v1.VoteChallengeResponse'
    },
    {
      '1': 'GetPostModLog',
      '2': '.dzeroth.moderation.v1.GetPostModLogRequest',
      '3': '.dzeroth.moderation.v1.GetPostModLogResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListPendingChallenges',
      '2': '.dzeroth.moderation.v1.ListPendingChallengesRequest',
      '3': '.dzeroth.moderation.v1.ListPendingChallengesResponse',
      '4': {'34': 1},
    },
  ],
};

@$core.Deprecated('Use challengeServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    ChallengeServiceBase$messageJson = {
  '.dzeroth.moderation.v1.CreateChallengeRequest': CreateChallengeRequest$json,
  '.dzeroth.moderation.v1.CreateChallengeResponse':
      CreateChallengeResponse$json,
  '.dzeroth.moderation.v1.Challenge': Challenge$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.moderation.v1.RespondToChallengeRequest':
      RespondToChallengeRequest$json,
  '.dzeroth.moderation.v1.RespondToChallengeResponse':
      RespondToChallengeResponse$json,
  '.dzeroth.moderation.v1.VoteChallengeRequest': VoteChallengeRequest$json,
  '.dzeroth.moderation.v1.VoteChallengeResponse': VoteChallengeResponse$json,
  '.dzeroth.moderation.v1.GetPostModLogRequest': GetPostModLogRequest$json,
  '.dzeroth.moderation.v1.GetPostModLogResponse': GetPostModLogResponse$json,
  '.dzeroth.moderation.v1.ModLogEntry': ModLogEntry$json,
  '.dzeroth.moderation.v1.ListPendingChallengesRequest':
      ListPendingChallengesRequest$json,
  '.dzeroth.moderation.v1.ListPendingChallengesResponse':
      ListPendingChallengesResponse$json,
};

/// Descriptor for `ChallengeService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List challengeServiceDescriptor = $convert.base64Decode(
    'ChBDaGFsbGVuZ2VTZXJ2aWNlEnAKD0NyZWF0ZUNoYWxsZW5nZRItLmR6ZXJvdGgubW9kZXJhdG'
    'lvbi52MS5DcmVhdGVDaGFsbGVuZ2VSZXF1ZXN0Gi4uZHplcm90aC5tb2RlcmF0aW9uLnYxLkNy'
    'ZWF0ZUNoYWxsZW5nZVJlc3BvbnNlEnkKElJlc3BvbmRUb0NoYWxsZW5nZRIwLmR6ZXJvdGgubW'
    '9kZXJhdGlvbi52MS5SZXNwb25kVG9DaGFsbGVuZ2VSZXF1ZXN0GjEuZHplcm90aC5tb2RlcmF0'
    'aW9uLnYxLlJlc3BvbmRUb0NoYWxsZW5nZVJlc3BvbnNlEmoKDVZvdGVDaGFsbGVuZ2USKy5kem'
    'Vyb3RoLm1vZGVyYXRpb24udjEuVm90ZUNoYWxsZW5nZVJlcXVlc3QaLC5kemVyb3RoLm1vZGVy'
    'YXRpb24udjEuVm90ZUNoYWxsZW5nZVJlc3BvbnNlEm8KDUdldFBvc3RNb2RMb2cSKy5kemVyb3'
    'RoLm1vZGVyYXRpb24udjEuR2V0UG9zdE1vZExvZ1JlcXVlc3QaLC5kemVyb3RoLm1vZGVyYXRp'
    'b24udjEuR2V0UG9zdE1vZExvZ1Jlc3BvbnNlIgOQAgEShwEKFUxpc3RQZW5kaW5nQ2hhbGxlbm'
    'dlcxIzLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5MaXN0UGVuZGluZ0NoYWxsZW5nZXNSZXF1ZXN0'
    'GjQuZHplcm90aC5tb2RlcmF0aW9uLnYxLkxpc3RQZW5kaW5nQ2hhbGxlbmdlc1Jlc3BvbnNlIg'
    'OQAgE=');
