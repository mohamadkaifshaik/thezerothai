// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/moderation.proto.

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

@$core.Deprecated('Use reportTargetTypeDescriptor instead')
const ReportTargetType$json = {
  '1': 'ReportTargetType',
  '2': [
    {'1': 'REPORT_TARGET_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'REPORT_TARGET_TYPE_POST', '2': 1},
    {'1': 'REPORT_TARGET_TYPE_ACCOUNT', '2': 2},
    {'1': 'REPORT_TARGET_TYPE_MESSAGE', '2': 3},
    {'1': 'REPORT_TARGET_TYPE_LIST', '2': 4},
    {'1': 'REPORT_TARGET_TYPE_COMMUNITY', '2': 5},
    {'1': 'REPORT_TARGET_TYPE_BEACON', '2': 6},
    {'1': 'REPORT_TARGET_TYPE_GROUP_MESSAGE', '2': 7},
  ],
};

/// Descriptor for `ReportTargetType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List reportTargetTypeDescriptor = $convert.base64Decode(
    'ChBSZXBvcnRUYXJnZXRUeXBlEiIKHlJFUE9SVF9UQVJHRVRfVFlQRV9VTlNQRUNJRklFRBAAEh'
    'sKF1JFUE9SVF9UQVJHRVRfVFlQRV9QT1NUEAESHgoaUkVQT1JUX1RBUkdFVF9UWVBFX0FDQ09V'
    'TlQQAhIeChpSRVBPUlRfVEFSR0VUX1RZUEVfTUVTU0FHRRADEhsKF1JFUE9SVF9UQVJHRVRfVF'
    'lQRV9MSVNUEAQSIAocUkVQT1JUX1RBUkdFVF9UWVBFX0NPTU1VTklUWRAFEh0KGVJFUE9SVF9U'
    'QVJHRVRfVFlQRV9CRUFDT04QBhIkCiBSRVBPUlRfVEFSR0VUX1RZUEVfR1JPVVBfTUVTU0FHRR'
    'AH');

@$core.Deprecated('Use reportReasonDescriptor instead')
const ReportReason$json = {
  '1': 'ReportReason',
  '2': [
    {'1': 'REPORT_REASON_UNSPECIFIED', '2': 0},
    {'1': 'REPORT_REASON_SPAM', '2': 1},
    {'1': 'REPORT_REASON_HARASSMENT', '2': 2},
    {'1': 'REPORT_REASON_HATE', '2': 3},
    {'1': 'REPORT_REASON_VIOLENCE', '2': 4},
    {'1': 'REPORT_REASON_SEXUAL', '2': 5},
    {'1': 'REPORT_REASON_SELF_HARM', '2': 6},
    {'1': 'REPORT_REASON_ILLEGAL', '2': 7},
    {'1': 'REPORT_REASON_IMPERSONATION', '2': 8},
    {'1': 'REPORT_REASON_OTHER', '2': 9},
    {'1': 'REPORT_REASON_CHILD_SAFETY', '2': 10},
    {'1': 'REPORT_REASON_SCAM', '2': 11},
    {'1': 'REPORT_REASON_CREDIBLE_THREAT', '2': 12},
    {'1': 'REPORT_REASON_PRIVACY', '2': 13},
  ],
};

/// Descriptor for `ReportReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List reportReasonDescriptor = $convert.base64Decode(
    'CgxSZXBvcnRSZWFzb24SHQoZUkVQT1JUX1JFQVNPTl9VTlNQRUNJRklFRBAAEhYKElJFUE9SVF'
    '9SRUFTT05fU1BBTRABEhwKGFJFUE9SVF9SRUFTT05fSEFSQVNTTUVOVBACEhYKElJFUE9SVF9S'
    'RUFTT05fSEFURRADEhoKFlJFUE9SVF9SRUFTT05fVklPTEVOQ0UQBBIYChRSRVBPUlRfUkVBU0'
    '9OX1NFWFVBTBAFEhsKF1JFUE9SVF9SRUFTT05fU0VMRl9IQVJNEAYSGQoVUkVQT1JUX1JFQVNP'
    'Tl9JTExFR0FMEAcSHwobUkVQT1JUX1JFQVNPTl9JTVBFUlNPTkFUSU9OEAgSFwoTUkVQT1JUX1'
    'JFQVNPTl9PVEhFUhAJEh4KGlJFUE9SVF9SRUFTT05fQ0hJTERfU0FGRVRZEAoSFgoSUkVQT1JU'
    'X1JFQVNPTl9TQ0FNEAsSIQodUkVQT1JUX1JFQVNPTl9DUkVESUJMRV9USFJFQVQQDBIZChVSRV'
    'BPUlRfUkVBU09OX1BSSVZBQ1kQDQ==');

@$core.Deprecated('Use staffRoleDescriptor instead')
const StaffRole$json = {
  '1': 'StaffRole',
  '2': [
    {'1': 'STAFF_ROLE_UNSPECIFIED', '2': 0},
    {'1': 'STAFF_ROLE_NONE', '2': 1},
    {'1': 'STAFF_ROLE_PLATFORM_MODERATOR', '2': 2},
    {'1': 'STAFF_ROLE_ADMIN', '2': 3},
  ],
};

/// Descriptor for `StaffRole`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List staffRoleDescriptor = $convert.base64Decode(
    'CglTdGFmZlJvbGUSGgoWU1RBRkZfUk9MRV9VTlNQRUNJRklFRBAAEhMKD1NUQUZGX1JPTEVfTk'
    '9ORRABEiEKHVNUQUZGX1JPTEVfUExBVEZPUk1fTU9ERVJBVE9SEAISFAoQU1RBRkZfUk9MRV9B'
    'RE1JThAD');

@$core.Deprecated('Use caseStateDescriptor instead')
const CaseState$json = {
  '1': 'CaseState',
  '2': [
    {'1': 'CASE_STATE_UNSPECIFIED', '2': 0},
    {'1': 'CASE_STATE_PENDING', '2': 1},
    {'1': 'CASE_STATE_IN_REVIEW', '2': 2},
    {'1': 'CASE_STATE_ACTIONED', '2': 3},
    {'1': 'CASE_STATE_DISMISSED', '2': 4},
    {'1': 'CASE_STATE_APPEALED', '2': 5},
    {'1': 'CASE_STATE_APPEAL_RESOLVED', '2': 6},
  ],
};

/// Descriptor for `CaseState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List caseStateDescriptor = $convert.base64Decode(
    'CglDYXNlU3RhdGUSGgoWQ0FTRV9TVEFURV9VTlNQRUNJRklFRBAAEhYKEkNBU0VfU1RBVEVfUE'
    'VORElORxABEhgKFENBU0VfU1RBVEVfSU5fUkVWSUVXEAISFwoTQ0FTRV9TVEFURV9BQ1RJT05F'
    'RBADEhgKFENBU0VfU1RBVEVfRElTTUlTU0VEEAQSFwoTQ0FTRV9TVEFURV9BUFBFQUxFRBAFEh'
    '4KGkNBU0VfU1RBVEVfQVBQRUFMX1JFU09MVkVEEAY=');

@$core.Deprecated('Use caseSeverityDescriptor instead')
const CaseSeverity$json = {
  '1': 'CaseSeverity',
  '2': [
    {'1': 'CASE_SEVERITY_UNSPECIFIED', '2': 0},
    {'1': 'CASE_SEVERITY_NORMAL', '2': 1},
    {'1': 'CASE_SEVERITY_HIGH', '2': 2},
    {'1': 'CASE_SEVERITY_URGENT', '2': 3},
  ],
};

/// Descriptor for `CaseSeverity`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List caseSeverityDescriptor = $convert.base64Decode(
    'CgxDYXNlU2V2ZXJpdHkSHQoZQ0FTRV9TRVZFUklUWV9VTlNQRUNJRklFRBAAEhgKFENBU0VfU0'
    'VWRVJJVFlfTk9STUFMEAESFgoSQ0FTRV9TRVZFUklUWV9ISUdIEAISGAoUQ0FTRV9TRVZFUklU'
    'WV9VUkdFTlQQAw==');

@$core.Deprecated('Use caseActionDescriptor instead')
const CaseAction$json = {
  '1': 'CaseAction',
  '2': [
    {'1': 'CASE_ACTION_UNSPECIFIED', '2': 0},
    {'1': 'CASE_ACTION_DISMISS', '2': 1},
    {'1': 'CASE_ACTION_TAKEDOWN_CONTENT', '2': 2},
    {'1': 'CASE_ACTION_ACCOUNT_ENFORCED', '2': 3},
  ],
};

/// Descriptor for `CaseAction`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List caseActionDescriptor = $convert.base64Decode(
    'CgpDYXNlQWN0aW9uEhsKF0NBU0VfQUNUSU9OX1VOU1BFQ0lGSUVEEAASFwoTQ0FTRV9BQ1RJT0'
    '5fRElTTUlTUxABEiAKHENBU0VfQUNUSU9OX1RBS0VET1dOX0NPTlRFTlQQAhIgChxDQVNFX0FD'
    'VElPTl9BQ0NPVU5UX0VORk9SQ0VEEAM=');

@$core.Deprecated('Use reporterAgeDescriptor instead')
const ReporterAge$json = {
  '1': 'ReporterAge',
  '2': [
    {'1': 'REPORTER_AGE_UNSPECIFIED', '2': 0},
    {'1': 'REPORTER_AGE_UNDER_1_DAY', '2': 1},
    {'1': 'REPORTER_AGE_UNDER_1_WEEK', '2': 2},
    {'1': 'REPORTER_AGE_OLDER', '2': 3},
  ],
};

/// Descriptor for `ReporterAge`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List reporterAgeDescriptor = $convert.base64Decode(
    'CgtSZXBvcnRlckFnZRIcChhSRVBPUlRFUl9BR0VfVU5TUEVDSUZJRUQQABIcChhSRVBPUlRFUl'
    '9BR0VfVU5ERVJfMV9EQVkQARIdChlSRVBPUlRFUl9BR0VfVU5ERVJfMV9XRUVLEAISFgoSUkVQ'
    'T1JURVJfQUdFX09MREVSEAM=');

@$core.Deprecated('Use enforcementKindDescriptor instead')
const EnforcementKind$json = {
  '1': 'EnforcementKind',
  '2': [
    {'1': 'ENFORCEMENT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'ENFORCEMENT_KIND_WARN', '2': 1},
    {'1': 'ENFORCEMENT_KIND_RESTRICT_POSTING', '2': 2},
    {'1': 'ENFORCEMENT_KIND_RESTRICT_MESSAGING', '2': 3},
    {'1': 'ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY', '2': 4},
    {'1': 'ENFORCEMENT_KIND_SUSPEND_TEMPORARY', '2': 5},
    {'1': 'ENFORCEMENT_KIND_BAN', '2': 6},
  ],
};

/// Descriptor for `EnforcementKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List enforcementKindDescriptor = $convert.base64Decode(
    'Cg9FbmZvcmNlbWVudEtpbmQSIAocRU5GT1JDRU1FTlRfS0lORF9VTlNQRUNJRklFRBAAEhkKFU'
    'VORk9SQ0VNRU5UX0tJTkRfV0FSThABEiUKIUVORk9SQ0VNRU5UX0tJTkRfUkVTVFJJQ1RfUE9T'
    'VElORxACEicKI0VORk9SQ0VNRU5UX0tJTkRfUkVTVFJJQ1RfTUVTU0FHSU5HEAMSKwonRU5GT1'
    'JDRU1FTlRfS0lORF9MRUFERVJCT0FSRF9ESVNRVUFMSUZZEAQSJgoiRU5GT1JDRU1FTlRfS0lO'
    'RF9TVVNQRU5EX1RFTVBPUkFSWRAFEhgKFEVORk9SQ0VNRU5UX0tJTkRfQkFOEAY=');

@$core.Deprecated('Use appealStateDescriptor instead')
const AppealState$json = {
  '1': 'AppealState',
  '2': [
    {'1': 'APPEAL_STATE_UNSPECIFIED', '2': 0},
    {'1': 'APPEAL_STATE_NONE', '2': 1},
    {'1': 'APPEAL_STATE_PENDING', '2': 2},
    {'1': 'APPEAL_STATE_UPHELD', '2': 3},
    {'1': 'APPEAL_STATE_OVERTURNED', '2': 4},
  ],
};

/// Descriptor for `AppealState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List appealStateDescriptor = $convert.base64Decode(
    'CgtBcHBlYWxTdGF0ZRIcChhBUFBFQUxfU1RBVEVfVU5TUEVDSUZJRUQQABIVChFBUFBFQUxfU1'
    'RBVEVfTk9ORRABEhgKFEFQUEVBTF9TVEFURV9QRU5ESU5HEAISFwoTQVBQRUFMX1NUQVRFX1VQ'
    'SEVMRBADEhsKF0FQUEVBTF9TVEFURV9PVkVSVFVSTkVEEAQ=');

@$core.Deprecated('Use appealDecisionDescriptor instead')
const AppealDecision$json = {
  '1': 'AppealDecision',
  '2': [
    {'1': 'APPEAL_DECISION_UNSPECIFIED', '2': 0},
    {'1': 'APPEAL_DECISION_UPHOLD', '2': 1},
    {'1': 'APPEAL_DECISION_OVERTURN', '2': 2},
  ],
};

/// Descriptor for `AppealDecision`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List appealDecisionDescriptor = $convert.base64Decode(
    'Cg5BcHBlYWxEZWNpc2lvbhIfChtBUFBFQUxfREVDSVNJT05fVU5TUEVDSUZJRUQQABIaChZBUF'
    'BFQUxfREVDSVNJT05fVVBIT0xEEAESHAoYQVBQRUFMX0RFQ0lTSU9OX09WRVJUVVJOEAI=');

@$core.Deprecated('Use reportContentRequestDescriptor instead')
const ReportContentRequest$json = {
  '1': 'ReportContentRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'target_type',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportTargetType',
      '10': 'targetType'
    },
    {'1': 'target_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'targetId'},
    {
      '1': 'reason',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportReason',
      '10': 'reason'
    },
    {'1': 'note', '3': 5, '4': 1, '5': 9, '10': 'note'},
    {'1': 'message_payload', '3': 6, '4': 1, '5': 12, '10': 'messagePayload'},
    {'1': 'device_token', '3': 7, '4': 1, '5': 9, '10': 'deviceToken'},
    {
      '1': 'message_edits',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ReportedMessageEdit',
      '10': 'messageEdits'
    },
  ],
};

/// Descriptor for `ReportContentRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportContentRequestDescriptor = $convert.base64Decode(
    'ChRSZXBvcnRDb250ZW50UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EkgKC3RhcmdldF90eXBlGAIgASgOMicuZHplcm90aC5tb2RlcmF0aW9uLnYxLlJl'
    'cG9ydFRhcmdldFR5cGVSCnRhcmdldFR5cGUSIQoJdGFyZ2V0X2lkGAMgASgJQgTo4BgCUgh0YX'
    'JnZXRJZBI7CgZyZWFzb24YBCABKA4yIy5kemVyb3RoLm1vZGVyYXRpb24udjEuUmVwb3J0UmVh'
    'c29uUgZyZWFzb24SEgoEbm90ZRgFIAEoCVIEbm90ZRInCg9tZXNzYWdlX3BheWxvYWQYBiABKA'
    'xSDm1lc3NhZ2VQYXlsb2FkEiEKDGRldmljZV90b2tlbhgHIAEoCVILZGV2aWNlVG9rZW4STwoN'
    'bWVzc2FnZV9lZGl0cxgIIAMoCzIqLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5SZXBvcnRlZE1lc3'
    'NhZ2VFZGl0UgxtZXNzYWdlRWRpdHM=');

@$core.Deprecated('Use reportedMessageEditDescriptor instead')
const ReportedMessageEdit$json = {
  '1': 'ReportedMessageEdit',
  '2': [
    {'1': 'message_id', '3': 1, '4': 1, '5': 9, '10': 'messageId'},
    {'1': 'payload', '3': 2, '4': 1, '5': 12, '10': 'payload'},
  ],
};

/// Descriptor for `ReportedMessageEdit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportedMessageEditDescriptor = $convert.base64Decode(
    'ChNSZXBvcnRlZE1lc3NhZ2VFZGl0Eh0KCm1lc3NhZ2VfaWQYASABKAlSCW1lc3NhZ2VJZBIYCg'
    'dwYXlsb2FkGAIgASgMUgdwYXlsb2Fk');

@$core.Deprecated('Use reportContentResponseDescriptor instead')
const ReportContentResponse$json = {
  '1': 'ReportContentResponse',
  '2': [
    {'1': 'report_id', '3': 1, '4': 1, '5': 9, '10': 'reportId'},
    {'1': 'already_reported', '3': 2, '4': 1, '5': 8, '10': 'alreadyReported'},
  ],
};

/// Descriptor for `ReportContentResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportContentResponseDescriptor = $convert.base64Decode(
    'ChVSZXBvcnRDb250ZW50UmVzcG9uc2USGwoJcmVwb3J0X2lkGAEgASgJUghyZXBvcnRJZBIpCh'
    'BhbHJlYWR5X3JlcG9ydGVkGAIgASgIUg9hbHJlYWR5UmVwb3J0ZWQ=');

@$core.Deprecated('Use reasonCountDescriptor instead')
const ReasonCount$json = {
  '1': 'ReasonCount',
  '2': [
    {
      '1': 'reason',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportReason',
      '10': 'reason'
    },
    {'1': 'count', '3': 2, '4': 1, '5': 5, '10': 'count'},
  ],
};

/// Descriptor for `ReasonCount`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reasonCountDescriptor = $convert.base64Decode(
    'CgtSZWFzb25Db3VudBI7CgZyZWFzb24YASABKA4yIy5kemVyb3RoLm1vZGVyYXRpb24udjEuUm'
    'Vwb3J0UmVhc29uUgZyZWFzb24SFAoFY291bnQYAiABKAVSBWNvdW50');

@$core.Deprecated('Use moderationCaseDescriptor instead')
const ModerationCase$json = {
  '1': 'ModerationCase',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
    {
      '1': 'target_type',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportTargetType',
      '10': 'targetType'
    },
    {'1': 'target_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'targetId'},
    {
      '1': 'target_owner_id',
      '3': 4,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'targetOwnerId'
    },
    {
      '1': 'state',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseState',
      '10': 'state'
    },
    {
      '1': 'severity',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseSeverity',
      '10': 'severity'
    },
    {'1': 'priority', '3': 7, '4': 1, '5': 3, '10': 'priority'},
    {'1': 'reporter_count', '3': 8, '4': 1, '5': 5, '10': 'reporterCount'},
    {
      '1': 'weighted_reporters',
      '3': 9,
      '4': 1,
      '5': 1,
      '10': 'weightedReporters'
    },
    {
      '1': 'reasons',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ReasonCount',
      '10': 'reasons'
    },
    {
      '1': 'first_reported_at',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'firstReportedAt'
    },
    {
      '1': 'last_reported_at',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastReportedAt'
    },
    {'1': 'claimed_by', '3': 13, '4': 1, '5': 9, '8': {}, '10': 'claimedBy'},
    {
      '1': 'claim_expires_at',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'claimExpiresAt'
    },
    {'1': 'version', '3': 15, '4': 1, '5': 3, '10': 'version'},
    {
      '1': 'resolution',
      '3': 16,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseAction',
      '10': 'resolution'
    },
    {'1': 'rule_code', '3': 17, '4': 1, '5': 9, '10': 'ruleCode'},
    {
      '1': 'resolved_at',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'resolvedAt'
    },
    {
      '1': 'preservation_hold',
      '3': 19,
      '4': 1,
      '5': 8,
      '10': 'preservationHold'
    },
    {'1': 'link_flags', '3': 20, '4': 3, '5': 9, '10': 'linkFlags'},
    {
      '1': 'cluster',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ReportClusterSummary',
      '10': 'cluster'
    },
  ],
};

/// Descriptor for `ModerationCase`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List moderationCaseDescriptor = $convert.base64Decode(
    'Cg5Nb2RlcmF0aW9uQ2FzZRIXCgdjYXNlX2lkGAEgASgJUgZjYXNlSWQSSAoLdGFyZ2V0X3R5cG'
    'UYAiABKA4yJy5kemVyb3RoLm1vZGVyYXRpb24udjEuUmVwb3J0VGFyZ2V0VHlwZVIKdGFyZ2V0'
    'VHlwZRIhCgl0YXJnZXRfaWQYAyABKAlCBOjgGAJSCHRhcmdldElkEiwKD3RhcmdldF9vd25lcl'
    '9pZBgEIAEoCUIE6OAYAVINdGFyZ2V0T3duZXJJZBI2CgVzdGF0ZRgFIAEoDjIgLmR6ZXJvdGgu'
    'bW9kZXJhdGlvbi52MS5DYXNlU3RhdGVSBXN0YXRlEj8KCHNldmVyaXR5GAYgASgOMiMuZHplcm'
    '90aC5tb2RlcmF0aW9uLnYxLkNhc2VTZXZlcml0eVIIc2V2ZXJpdHkSGgoIcHJpb3JpdHkYByAB'
    'KANSCHByaW9yaXR5EiUKDnJlcG9ydGVyX2NvdW50GAggASgFUg1yZXBvcnRlckNvdW50Ei0KEn'
    'dlaWdodGVkX3JlcG9ydGVycxgJIAEoAVIRd2VpZ2h0ZWRSZXBvcnRlcnMSPAoHcmVhc29ucxgK'
    'IAMoCzIiLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5SZWFzb25Db3VudFIHcmVhc29ucxJGChFmaX'
    'JzdF9yZXBvcnRlZF9hdBgLIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSD2ZpcnN0'
    'UmVwb3J0ZWRBdBJEChBsYXN0X3JlcG9ydGVkX2F0GAwgASgLMhouZ29vZ2xlLnByb3RvYnVmLl'
    'RpbWVzdGFtcFIObGFzdFJlcG9ydGVkQXQSIwoKY2xhaW1lZF9ieRgNIAEoCUIE6OAYAVIJY2xh'
    'aW1lZEJ5EkQKEGNsYWltX2V4cGlyZXNfYXQYDiABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZX'
    'N0YW1wUg5jbGFpbUV4cGlyZXNBdBIYCgd2ZXJzaW9uGA8gASgDUgd2ZXJzaW9uEkEKCnJlc29s'
    'dXRpb24YECABKA4yIS5kemVyb3RoLm1vZGVyYXRpb24udjEuQ2FzZUFjdGlvblIKcmVzb2x1dG'
    'lvbhIbCglydWxlX2NvZGUYESABKAlSCHJ1bGVDb2RlEjsKC3Jlc29sdmVkX2F0GBIgASgLMhou'
    'Z29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKcmVzb2x2ZWRBdBIrChFwcmVzZXJ2YXRpb25faG'
    '9sZBgTIAEoCFIQcHJlc2VydmF0aW9uSG9sZBIdCgpsaW5rX2ZsYWdzGBQgAygJUglsaW5rRmxh'
    'Z3MSRQoHY2x1c3RlchgVIAEoCzIrLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5SZXBvcnRDbHVzdG'
    'VyU3VtbWFyeVIHY2x1c3Rlcg==');

@$core.Deprecated('Use reportClusterSummaryDescriptor instead')
const ReportClusterSummary$json = {
  '1': 'ReportClusterSummary',
  '2': [
    {'1': 'unique_devices', '3': 1, '4': 1, '5': 5, '10': 'uniqueDevices'},
    {'1': 'unique_subnets', '3': 2, '4': 1, '5': 5, '10': 'uniqueSubnets'},
    {'1': 'burst_count_5m', '3': 3, '4': 1, '5': 5, '10': 'burstCount5m'},
    {
      '1': 'young_account_count',
      '3': 4,
      '4': 1,
      '5': 5,
      '10': 'youngAccountCount'
    },
    {
      '1': 'last_burst_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastBurstAt'
    },
    {'1': 'locked_down', '3': 6, '4': 1, '5': 8, '10': 'lockedDown'},
  ],
};

/// Descriptor for `ReportClusterSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportClusterSummaryDescriptor = $convert.base64Decode(
    'ChRSZXBvcnRDbHVzdGVyU3VtbWFyeRIlCg51bmlxdWVfZGV2aWNlcxgBIAEoBVINdW5pcXVlRG'
    'V2aWNlcxIlCg51bmlxdWVfc3VibmV0cxgCIAEoBVINdW5pcXVlU3VibmV0cxIkCg5idXJzdF9j'
    'b3VudF81bRgDIAEoBVIMYnVyc3RDb3VudDVtEi4KE3lvdW5nX2FjY291bnRfY291bnQYBCABKA'
    'VSEXlvdW5nQWNjb3VudENvdW50Ej4KDWxhc3RfYnVyc3RfYXQYBSABKAsyGi5nb29nbGUucHJv'
    'dG9idWYuVGltZXN0YW1wUgtsYXN0QnVyc3RBdBIfCgtsb2NrZWRfZG93bhgGIAEoCFIKbG9ja2'
    'VkRG93bg==');

@$core.Deprecated('Use caseReportDescriptor instead')
const CaseReport$json = {
  '1': 'CaseReport',
  '2': [
    {'1': 'report_id', '3': 1, '4': 1, '5': 9, '10': 'reportId'},
    {
      '1': 'reason',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportReason',
      '10': 'reason'
    },
    {'1': 'note', '3': 3, '4': 1, '5': 9, '10': 'note'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'reporter_age',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReporterAge',
      '10': 'reporterAge'
    },
    {'1': 'reporter_id', '3': 6, '4': 1, '5': 9, '8': {}, '10': 'reporterId'},
    {'1': 'open', '3': 7, '4': 1, '5': 8, '10': 'open'},
  ],
};

/// Descriptor for `CaseReport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List caseReportDescriptor = $convert.base64Decode(
    'CgpDYXNlUmVwb3J0EhsKCXJlcG9ydF9pZBgBIAEoCVIIcmVwb3J0SWQSOwoGcmVhc29uGAIgAS'
    'gOMiMuZHplcm90aC5tb2RlcmF0aW9uLnYxLlJlcG9ydFJlYXNvblIGcmVhc29uEhIKBG5vdGUY'
    'AyABKAlSBG5vdGUSOQoKY3JlYXRlZF9hdBgEIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3'
    'RhbXBSCWNyZWF0ZWRBdBJFCgxyZXBvcnRlcl9hZ2UYBSABKA4yIi5kemVyb3RoLm1vZGVyYXRp'
    'b24udjEuUmVwb3J0ZXJBZ2VSC3JlcG9ydGVyQWdlEiUKC3JlcG9ydGVyX2lkGAYgASgJQgTo4B'
    'gBUgpyZXBvcnRlcklkEhIKBG9wZW4YByABKAhSBG9wZW4=');

@$core.Deprecated('Use caseEvidenceDescriptor instead')
const CaseEvidence$json = {
  '1': 'CaseEvidence',
  '2': [
    {
      '1': 'fields',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.EvidenceField',
      '10': 'fields'
    },
    {'1': 'media_ids', '3': 2, '4': 3, '5': 9, '10': 'mediaIds'},
    {
      '1': 'message_encrypted',
      '3': 3,
      '4': 1,
      '5': 8,
      '10': 'messageEncrypted'
    },
    {'1': 'message_verified', '3': 4, '4': 1, '5': 8, '10': 'messageVerified'},
    {'1': 'text_expired', '3': 5, '4': 1, '5': 8, '10': 'textExpired'},
    {
      '1': 'message_edits',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.CaseMessageEdit',
      '10': 'messageEdits'
    },
  ],
};

/// Descriptor for `CaseEvidence`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List caseEvidenceDescriptor = $convert.base64Decode(
    'CgxDYXNlRXZpZGVuY2USPAoGZmllbGRzGAEgAygLMiQuZHplcm90aC5tb2RlcmF0aW9uLnYxLk'
    'V2aWRlbmNlRmllbGRSBmZpZWxkcxIbCgltZWRpYV9pZHMYAiADKAlSCG1lZGlhSWRzEisKEW1l'
    'c3NhZ2VfZW5jcnlwdGVkGAMgASgIUhBtZXNzYWdlRW5jcnlwdGVkEikKEG1lc3NhZ2VfdmVyaW'
    'ZpZWQYBCABKAhSD21lc3NhZ2VWZXJpZmllZBIhCgx0ZXh0X2V4cGlyZWQYBSABKAhSC3RleHRF'
    'eHBpcmVkEksKDW1lc3NhZ2VfZWRpdHMYBiADKAsyJi5kemVyb3RoLm1vZGVyYXRpb24udjEuQ2'
    'FzZU1lc3NhZ2VFZGl0UgxtZXNzYWdlRWRpdHM=');

@$core.Deprecated('Use caseMessageEditDescriptor instead')
const CaseMessageEdit$json = {
  '1': 'CaseMessageEdit',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '10': 'text'},
    {'1': 'verified', '3': 2, '4': 1, '5': 8, '10': 'verified'},
    {
      '1': 'sent_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'sentAt'
    },
  ],
};

/// Descriptor for `CaseMessageEdit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List caseMessageEditDescriptor = $convert.base64Decode(
    'Cg9DYXNlTWVzc2FnZUVkaXQSEgoEdGV4dBgBIAEoCVIEdGV4dBIaCgh2ZXJpZmllZBgCIAEoCF'
    'IIdmVyaWZpZWQSMwoHc2VudF9hdBgDIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBS'
    'BnNlbnRBdA==');

@$core.Deprecated('Use evidenceFieldDescriptor instead')
const EvidenceField$json = {
  '1': 'EvidenceField',
  '2': [
    {'1': 'label', '3': 1, '4': 1, '5': 9, '10': 'label'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
};

/// Descriptor for `EvidenceField`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List evidenceFieldDescriptor = $convert.base64Decode(
    'Cg1FdmlkZW5jZUZpZWxkEhQKBWxhYmVsGAEgASgJUgVsYWJlbBIUCgV2YWx1ZRgCIAEoCVIFdm'
    'FsdWU=');

@$core.Deprecated('Use auditTrailEntryDescriptor instead')
const AuditTrailEntry$json = {
  '1': 'AuditTrailEntry',
  '2': [
    {'1': 'action', '3': 1, '4': 1, '5': 9, '10': 'action'},
    {
      '1': 'actor_role',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.StaffRole',
      '10': 'actorRole'
    },
    {'1': 'actor_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'actorId'},
    {'1': 'prior_state', '3': 4, '4': 1, '5': 9, '10': 'priorState'},
    {'1': 'new_state', '3': 5, '4': 1, '5': 9, '10': 'newState'},
    {'1': 'reason_code', '3': 6, '4': 1, '5': 9, '10': 'reasonCode'},
    {'1': 'note', '3': 7, '4': 1, '5': 9, '10': 'note'},
    {
      '1': 'at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'at'
    },
  ],
};

/// Descriptor for `AuditTrailEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List auditTrailEntryDescriptor = $convert.base64Decode(
    'Cg9BdWRpdFRyYWlsRW50cnkSFgoGYWN0aW9uGAEgASgJUgZhY3Rpb24SPwoKYWN0b3Jfcm9sZR'
    'gCIAEoDjIgLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5TdGFmZlJvbGVSCWFjdG9yUm9sZRIfCghh'
    'Y3Rvcl9pZBgDIAEoCUIE6OAYAVIHYWN0b3JJZBIfCgtwcmlvcl9zdGF0ZRgEIAEoCVIKcHJpb3'
    'JTdGF0ZRIbCgluZXdfc3RhdGUYBSABKAlSCG5ld1N0YXRlEh8KC3JlYXNvbl9jb2RlGAYgASgJ'
    'UgpyZWFzb25Db2RlEhIKBG5vdGUYByABKAlSBG5vdGUSKgoCYXQYCCABKAsyGi5nb29nbGUucH'
    'JvdG9idWYuVGltZXN0YW1wUgJhdA==');

@$core.Deprecated('Use getStaffRoleRequestDescriptor instead')
const GetStaffRoleRequest$json = {
  '1': 'GetStaffRoleRequest',
};

/// Descriptor for `GetStaffRoleRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStaffRoleRequestDescriptor =
    $convert.base64Decode('ChNHZXRTdGFmZlJvbGVSZXF1ZXN0');

@$core.Deprecated('Use getStaffRoleResponseDescriptor instead')
const GetStaffRoleResponse$json = {
  '1': 'GetStaffRoleResponse',
  '2': [
    {
      '1': 'role',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.StaffRole',
      '10': 'role'
    },
  ],
};

/// Descriptor for `GetStaffRoleResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStaffRoleResponseDescriptor = $convert.base64Decode(
    'ChRHZXRTdGFmZlJvbGVSZXNwb25zZRI0CgRyb2xlGAEgASgOMiAuZHplcm90aC5tb2RlcmF0aW'
    '9uLnYxLlN0YWZmUm9sZVIEcm9sZQ==');

@$core.Deprecated('Use listCasesRequestDescriptor instead')
const ListCasesRequest$json = {
  '1': 'ListCasesRequest',
  '2': [
    {
      '1': 'state',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseState',
      '10': 'state'
    },
    {
      '1': 'target_type',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportTargetType',
      '10': 'targetType'
    },
    {
      '1': 'severity',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseSeverity',
      '10': 'severity'
    },
    {'1': 'page_size', '3': 4, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 5, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListCasesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCasesRequestDescriptor = $convert.base64Decode(
    'ChBMaXN0Q2FzZXNSZXF1ZXN0EjYKBXN0YXRlGAEgASgOMiAuZHplcm90aC5tb2RlcmF0aW9uLn'
    'YxLkNhc2VTdGF0ZVIFc3RhdGUSSAoLdGFyZ2V0X3R5cGUYAiABKA4yJy5kemVyb3RoLm1vZGVy'
    'YXRpb24udjEuUmVwb3J0VGFyZ2V0VHlwZVIKdGFyZ2V0VHlwZRI/CghzZXZlcml0eRgDIAEoDj'
    'IjLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5DYXNlU2V2ZXJpdHlSCHNldmVyaXR5EhsKCXBhZ2Vf'
    'c2l6ZRgEIAEoBVIIcGFnZVNpemUSHQoKcGFnZV90b2tlbhgFIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use listCasesResponseDescriptor instead')
const ListCasesResponse$json = {
  '1': 'ListCasesResponse',
  '2': [
    {
      '1': 'cases',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModerationCase',
      '10': 'cases'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListCasesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCasesResponseDescriptor = $convert.base64Decode(
    'ChFMaXN0Q2FzZXNSZXNwb25zZRI7CgVjYXNlcxgBIAMoCzIlLmR6ZXJvdGgubW9kZXJhdGlvbi'
    '52MS5Nb2RlcmF0aW9uQ2FzZVIFY2FzZXMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0'
    'UGFnZVRva2Vu');

@$core.Deprecated('Use getCaseRequestDescriptor instead')
const GetCaseRequest$json = {
  '1': 'GetCaseRequest',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
  ],
};

/// Descriptor for `GetCaseRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCaseRequestDescriptor = $convert
    .base64Decode('Cg5HZXRDYXNlUmVxdWVzdBIXCgdjYXNlX2lkGAEgASgJUgZjYXNlSWQ=');

@$core.Deprecated('Use getCaseResponseDescriptor instead')
const GetCaseResponse$json = {
  '1': 'GetCaseResponse',
  '2': [
    {
      '1': 'case',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModerationCase',
      '10': 'case'
    },
    {
      '1': 'reports',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.CaseReport',
      '10': 'reports'
    },
    {
      '1': 'evidence',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.CaseEvidence',
      '10': 'evidence'
    },
    {
      '1': 'audit',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.AuditTrailEntry',
      '10': 'audit'
    },
    {
      '1': 'account_history',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.AccountHistoryEntry',
      '10': 'accountHistory'
    },
  ],
};

/// Descriptor for `GetCaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCaseResponseDescriptor = $convert.base64Decode(
    'Cg9HZXRDYXNlUmVzcG9uc2USOQoEY2FzZRgBIAEoCzIlLmR6ZXJvdGgubW9kZXJhdGlvbi52MS'
    '5Nb2RlcmF0aW9uQ2FzZVIEY2FzZRI7CgdyZXBvcnRzGAIgAygLMiEuZHplcm90aC5tb2RlcmF0'
    'aW9uLnYxLkNhc2VSZXBvcnRSB3JlcG9ydHMSPwoIZXZpZGVuY2UYAyABKAsyIy5kemVyb3RoLm'
    '1vZGVyYXRpb24udjEuQ2FzZUV2aWRlbmNlUghldmlkZW5jZRI8CgVhdWRpdBgEIAMoCzImLmR6'
    'ZXJvdGgubW9kZXJhdGlvbi52MS5BdWRpdFRyYWlsRW50cnlSBWF1ZGl0ElMKD2FjY291bnRfaG'
    'lzdG9yeRgFIAMoCzIqLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5BY2NvdW50SGlzdG9yeUVudHJ5'
    'Ug5hY2NvdW50SGlzdG9yeQ==');

@$core.Deprecated('Use accountHistoryEntryDescriptor instead')
const AccountHistoryEntry$json = {
  '1': 'AccountHistoryEntry',
  '2': [
    {
      '1': 'enforcement_kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.EnforcementKind',
      '10': 'enforcementKind'
    },
    {'1': 'rule_code', '3': 2, '4': 1, '5': 9, '10': 'ruleCode'},
    {
      '1': 'decided_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'decidedAt'
    },
    {'1': 'decided_by_you', '3': 4, '4': 1, '5': 8, '10': 'decidedByYou'},
    {
      '1': 'appeal_state',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.AppealState',
      '10': 'appealState'
    },
    {
      '1': 'expires_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
    {'1': 'case_id', '3': 7, '4': 1, '5': 9, '10': 'caseId'},
  ],
};

/// Descriptor for `AccountHistoryEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List accountHistoryEntryDescriptor = $convert.base64Decode(
    'ChNBY2NvdW50SGlzdG9yeUVudHJ5ElEKEGVuZm9yY2VtZW50X2tpbmQYASABKA4yJi5kemVyb3'
    'RoLm1vZGVyYXRpb24udjEuRW5mb3JjZW1lbnRLaW5kUg9lbmZvcmNlbWVudEtpbmQSGwoJcnVs'
    'ZV9jb2RlGAIgASgJUghydWxlQ29kZRI5CgpkZWNpZGVkX2F0GAMgASgLMhouZ29vZ2xlLnByb3'
    'RvYnVmLlRpbWVzdGFtcFIJZGVjaWRlZEF0EiQKDmRlY2lkZWRfYnlfeW91GAQgASgIUgxkZWNp'
    'ZGVkQnlZb3USRQoMYXBwZWFsX3N0YXRlGAUgASgOMiIuZHplcm90aC5tb2RlcmF0aW9uLnYxLk'
    'FwcGVhbFN0YXRlUgthcHBlYWxTdGF0ZRI5CgpleHBpcmVzX2F0GAYgASgLMhouZ29vZ2xlLnBy'
    'b3RvYnVmLlRpbWVzdGFtcFIJZXhwaXJlc0F0EhcKB2Nhc2VfaWQYByABKAlSBmNhc2VJZA==');

@$core.Deprecated('Use claimCaseRequestDescriptor instead')
const ClaimCaseRequest$json = {
  '1': 'ClaimCaseRequest',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `ClaimCaseRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List claimCaseRequestDescriptor = $convert.base64Decode(
    'ChBDbGFpbUNhc2VSZXF1ZXN0EhcKB2Nhc2VfaWQYASABKAlSBmNhc2VJZBIpChBleHBlY3RlZF'
    '92ZXJzaW9uGAIgASgDUg9leHBlY3RlZFZlcnNpb24=');

@$core.Deprecated('Use claimCaseResponseDescriptor instead')
const ClaimCaseResponse$json = {
  '1': 'ClaimCaseResponse',
  '2': [
    {
      '1': 'case',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModerationCase',
      '10': 'case'
    },
  ],
};

/// Descriptor for `ClaimCaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List claimCaseResponseDescriptor = $convert.base64Decode(
    'ChFDbGFpbUNhc2VSZXNwb25zZRI5CgRjYXNlGAEgASgLMiUuZHplcm90aC5tb2RlcmF0aW9uLn'
    'YxLk1vZGVyYXRpb25DYXNlUgRjYXNl');

@$core.Deprecated('Use releaseCaseRequestDescriptor instead')
const ReleaseCaseRequest$json = {
  '1': 'ReleaseCaseRequest',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 3, '10': 'expectedVersion'},
  ],
};

/// Descriptor for `ReleaseCaseRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List releaseCaseRequestDescriptor = $convert.base64Decode(
    'ChJSZWxlYXNlQ2FzZVJlcXVlc3QSFwoHY2FzZV9pZBgBIAEoCVIGY2FzZUlkEikKEGV4cGVjdG'
    'VkX3ZlcnNpb24YAiABKANSD2V4cGVjdGVkVmVyc2lvbg==');

@$core.Deprecated('Use releaseCaseResponseDescriptor instead')
const ReleaseCaseResponse$json = {
  '1': 'ReleaseCaseResponse',
  '2': [
    {
      '1': 'case',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModerationCase',
      '10': 'case'
    },
  ],
};

/// Descriptor for `ReleaseCaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List releaseCaseResponseDescriptor = $convert.base64Decode(
    'ChNSZWxlYXNlQ2FzZVJlc3BvbnNlEjkKBGNhc2UYASABKAsyJS5kemVyb3RoLm1vZGVyYXRpb2'
    '4udjEuTW9kZXJhdGlvbkNhc2VSBGNhc2U=');

@$core.Deprecated('Use resolveCaseRequestDescriptor instead')
const ResolveCaseRequest$json = {
  '1': 'ResolveCaseRequest',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 3, '10': 'expectedVersion'},
    {
      '1': 'action',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.CaseAction',
      '10': 'action'
    },
    {'1': 'rule_code', '3': 4, '4': 1, '5': 9, '10': 'ruleCode'},
    {'1': 'note', '3': 5, '4': 1, '5': 9, '10': 'note'},
    {'1': 'idempotency_key', '3': 6, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `ResolveCaseRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveCaseRequestDescriptor = $convert.base64Decode(
    'ChJSZXNvbHZlQ2FzZVJlcXVlc3QSFwoHY2FzZV9pZBgBIAEoCVIGY2FzZUlkEikKEGV4cGVjdG'
    'VkX3ZlcnNpb24YAiABKANSD2V4cGVjdGVkVmVyc2lvbhI5CgZhY3Rpb24YAyABKA4yIS5kemVy'
    'b3RoLm1vZGVyYXRpb24udjEuQ2FzZUFjdGlvblIGYWN0aW9uEhsKCXJ1bGVfY29kZRgEIAEoCV'
    'IIcnVsZUNvZGUSEgoEbm90ZRgFIAEoCVIEbm90ZRInCg9pZGVtcG90ZW5jeV9rZXkYBiABKAlS'
    'DmlkZW1wb3RlbmN5S2V5');

@$core.Deprecated('Use resolveCaseResponseDescriptor instead')
const ResolveCaseResponse$json = {
  '1': 'ResolveCaseResponse',
  '2': [
    {
      '1': 'case',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.ModerationCase',
      '10': 'case'
    },
    {'1': 'reports_resolved', '3': 2, '4': 1, '5': 5, '10': 'reportsResolved'},
  ],
};

/// Descriptor for `ResolveCaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveCaseResponseDescriptor = $convert.base64Decode(
    'ChNSZXNvbHZlQ2FzZVJlc3BvbnNlEjkKBGNhc2UYASABKAsyJS5kemVyb3RoLm1vZGVyYXRpb2'
    '4udjEuTW9kZXJhdGlvbkNhc2VSBGNhc2USKQoQcmVwb3J0c19yZXNvbHZlZBgCIAEoBVIPcmVw'
    'b3J0c1Jlc29sdmVk');

@$core.Deprecated('Use enforcementDescriptor instead')
const Enforcement$json = {
  '1': 'Enforcement',
  '2': [
    {'1': 'enforcement_id', '3': 1, '4': 1, '5': 9, '10': 'enforcementId'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.EnforcementKind',
      '10': 'kind'
    },
    {'1': 'rule_code', '3': 3, '4': 1, '5': 9, '10': 'ruleCode'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'expires_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
    {'1': 'active', '3': 6, '4': 1, '5': 8, '10': 'active'},
    {
      '1': 'appeal_state',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.AppealState',
      '10': 'appealState'
    },
    {
      '1': 'target_type',
      '3': 8,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.ReportTargetType',
      '10': 'targetType'
    },
    {'1': 'content_id', '3': 9, '4': 1, '5': 9, '10': 'contentId'},
    {
      '1': 'appeal_decided_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'appealDecidedAt'
    },
    {'1': 'message', '3': 11, '4': 1, '5': 9, '10': 'message'},
  ],
};

/// Descriptor for `Enforcement`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List enforcementDescriptor = $convert.base64Decode(
    'CgtFbmZvcmNlbWVudBIlCg5lbmZvcmNlbWVudF9pZBgBIAEoCVINZW5mb3JjZW1lbnRJZBI6Cg'
    'RraW5kGAIgASgOMiYuZHplcm90aC5tb2RlcmF0aW9uLnYxLkVuZm9yY2VtZW50S2luZFIEa2lu'
    'ZBIbCglydWxlX2NvZGUYAyABKAlSCHJ1bGVDb2RlEjkKCmNyZWF0ZWRfYXQYBCABKAsyGi5nb2'
    '9nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQSOQoKZXhwaXJlc19hdBgFIAEoCzIa'
    'Lmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCWV4cGlyZXNBdBIWCgZhY3RpdmUYBiABKAhSBm'
    'FjdGl2ZRJFCgxhcHBlYWxfc3RhdGUYByABKA4yIi5kemVyb3RoLm1vZGVyYXRpb24udjEuQXBw'
    'ZWFsU3RhdGVSC2FwcGVhbFN0YXRlEkgKC3RhcmdldF90eXBlGAggASgOMicuZHplcm90aC5tb2'
    'RlcmF0aW9uLnYxLlJlcG9ydFRhcmdldFR5cGVSCnRhcmdldFR5cGUSHQoKY29udGVudF9pZBgJ'
    'IAEoCVIJY29udGVudElkEkYKEWFwcGVhbF9kZWNpZGVkX2F0GAogASgLMhouZ29vZ2xlLnByb3'
    'RvYnVmLlRpbWVzdGFtcFIPYXBwZWFsRGVjaWRlZEF0EhgKB21lc3NhZ2UYCyABKAlSB21lc3Nh'
    'Z2U=');

@$core.Deprecated('Use staffEnforcementDescriptor instead')
const StaffEnforcement$json = {
  '1': 'StaffEnforcement',
  '2': [
    {
      '1': 'enforcement',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Enforcement',
      '10': 'enforcement'
    },
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'issued_by', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'issuedBy'},
    {'1': 'case_id', '3': 4, '4': 1, '5': 9, '10': 'caseId'},
    {'1': 'note', '3': 5, '4': 1, '5': 9, '10': 'note'},
    {'1': 'appeal_text', '3': 6, '4': 1, '5': 9, '10': 'appealText'},
    {
      '1': 'appealed_at',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'appealedAt'
    },
  ],
};

/// Descriptor for `StaffEnforcement`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List staffEnforcementDescriptor = $convert.base64Decode(
    'ChBTdGFmZkVuZm9yY2VtZW50EkQKC2VuZm9yY2VtZW50GAEgASgLMiIuZHplcm90aC5tb2Rlcm'
    'F0aW9uLnYxLkVuZm9yY2VtZW50UgtlbmZvcmNlbWVudBIdCgd1c2VyX2lkGAIgASgJQgTo4BgB'
    'UgZ1c2VySWQSIQoJaXNzdWVkX2J5GAMgASgJQgTo4BgBUghpc3N1ZWRCeRIXCgdjYXNlX2lkGA'
    'QgASgJUgZjYXNlSWQSEgoEbm90ZRgFIAEoCVIEbm90ZRIfCgthcHBlYWxfdGV4dBgGIAEoCVIK'
    'YXBwZWFsVGV4dBI7CgthcHBlYWxlZF9hdBgHIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3'
    'RhbXBSCmFwcGVhbGVkQXQ=');

@$core.Deprecated('Use getMyEnforcementsRequestDescriptor instead')
const GetMyEnforcementsRequest$json = {
  '1': 'GetMyEnforcementsRequest',
};

/// Descriptor for `GetMyEnforcementsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getMyEnforcementsRequestDescriptor =
    $convert.base64Decode('ChhHZXRNeUVuZm9yY2VtZW50c1JlcXVlc3Q=');

@$core.Deprecated('Use getMyEnforcementsResponseDescriptor instead')
const GetMyEnforcementsResponse$json = {
  '1': 'GetMyEnforcementsResponse',
  '2': [
    {
      '1': 'enforcements',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Enforcement',
      '10': 'enforcements'
    },
  ],
};

/// Descriptor for `GetMyEnforcementsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getMyEnforcementsResponseDescriptor =
    $convert.base64Decode(
        'ChlHZXRNeUVuZm9yY2VtZW50c1Jlc3BvbnNlEkYKDGVuZm9yY2VtZW50cxgBIAMoCzIiLmR6ZX'
        'JvdGgubW9kZXJhdGlvbi52MS5FbmZvcmNlbWVudFIMZW5mb3JjZW1lbnRz');

@$core.Deprecated('Use submitAppealRequestDescriptor instead')
const SubmitAppealRequest$json = {
  '1': 'SubmitAppealRequest',
  '2': [
    {'1': 'enforcement_id', '3': 1, '4': 1, '5': 9, '10': 'enforcementId'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'idempotency_key', '3': 3, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `SubmitAppealRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List submitAppealRequestDescriptor = $convert.base64Decode(
    'ChNTdWJtaXRBcHBlYWxSZXF1ZXN0EiUKDmVuZm9yY2VtZW50X2lkGAEgASgJUg1lbmZvcmNlbW'
    'VudElkEhIKBHRleHQYAiABKAlSBHRleHQSJwoPaWRlbXBvdGVuY3lfa2V5GAMgASgJUg5pZGVt'
    'cG90ZW5jeUtleQ==');

@$core.Deprecated('Use submitAppealResponseDescriptor instead')
const SubmitAppealResponse$json = {
  '1': 'SubmitAppealResponse',
  '2': [
    {
      '1': 'enforcement',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.Enforcement',
      '10': 'enforcement'
    },
  ],
};

/// Descriptor for `SubmitAppealResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List submitAppealResponseDescriptor = $convert.base64Decode(
    'ChRTdWJtaXRBcHBlYWxSZXNwb25zZRJECgtlbmZvcmNlbWVudBgBIAEoCzIiLmR6ZXJvdGgubW'
    '9kZXJhdGlvbi52MS5FbmZvcmNlbWVudFILZW5mb3JjZW1lbnQ=');

@$core.Deprecated('Use enforceAccountRequestDescriptor instead')
const EnforceAccountRequest$json = {
  '1': 'EnforceAccountRequest',
  '2': [
    {'1': 'case_id', '3': 1, '4': 1, '5': 9, '10': 'caseId'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.EnforcementKind',
      '10': 'kind'
    },
    {'1': 'duration_days', '3': 3, '4': 1, '5': 5, '10': 'durationDays'},
    {'1': 'rule_code', '3': 4, '4': 1, '5': 9, '10': 'ruleCode'},
    {'1': 'note', '3': 5, '4': 1, '5': 9, '10': 'note'},
    {'1': 'idempotency_key', '3': 6, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'message_to_author', '3': 7, '4': 1, '5': 9, '10': 'messageToAuthor'},
  ],
};

/// Descriptor for `EnforceAccountRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List enforceAccountRequestDescriptor = $convert.base64Decode(
    'ChVFbmZvcmNlQWNjb3VudFJlcXVlc3QSFwoHY2FzZV9pZBgBIAEoCVIGY2FzZUlkEjoKBGtpbm'
    'QYAiABKA4yJi5kemVyb3RoLm1vZGVyYXRpb24udjEuRW5mb3JjZW1lbnRLaW5kUgRraW5kEiMK'
    'DWR1cmF0aW9uX2RheXMYAyABKAVSDGR1cmF0aW9uRGF5cxIbCglydWxlX2NvZGUYBCABKAlSCH'
    'J1bGVDb2RlEhIKBG5vdGUYBSABKAlSBG5vdGUSJwoPaWRlbXBvdGVuY3lfa2V5GAYgASgJUg5p'
    'ZGVtcG90ZW5jeUtleRIqChFtZXNzYWdlX3RvX2F1dGhvchgHIAEoCVIPbWVzc2FnZVRvQXV0aG'
    '9y');

@$core.Deprecated('Use enforceAccountResponseDescriptor instead')
const EnforceAccountResponse$json = {
  '1': 'EnforceAccountResponse',
  '2': [
    {
      '1': 'enforcement',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.StaffEnforcement',
      '10': 'enforcement'
    },
  ],
};

/// Descriptor for `EnforceAccountResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List enforceAccountResponseDescriptor =
    $convert.base64Decode(
        'ChZFbmZvcmNlQWNjb3VudFJlc3BvbnNlEkkKC2VuZm9yY2VtZW50GAEgASgLMicuZHplcm90aC'
        '5tb2RlcmF0aW9uLnYxLlN0YWZmRW5mb3JjZW1lbnRSC2VuZm9yY2VtZW50');

@$core.Deprecated('Use listAppealsRequestDescriptor instead')
const ListAppealsRequest$json = {
  '1': 'ListAppealsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListAppealsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAppealsRequestDescriptor = $convert.base64Decode(
    'ChJMaXN0QXBwZWFsc1JlcXVlc3QSGwoJcGFnZV9zaXplGAEgASgFUghwYWdlU2l6ZRIdCgpwYW'
    'dlX3Rva2VuGAIgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use listAppealsResponseDescriptor instead')
const ListAppealsResponse$json = {
  '1': 'ListAppealsResponse',
  '2': [
    {
      '1': 'appeals',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.moderation.v1.StaffEnforcement',
      '10': 'appeals'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListAppealsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAppealsResponseDescriptor = $convert.base64Decode(
    'ChNMaXN0QXBwZWFsc1Jlc3BvbnNlEkEKB2FwcGVhbHMYASADKAsyJy5kemVyb3RoLm1vZGVyYX'
    'Rpb24udjEuU3RhZmZFbmZvcmNlbWVudFIHYXBwZWFscxImCg9uZXh0X3BhZ2VfdG9rZW4YAiAB'
    'KAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use resolveAppealRequestDescriptor instead')
const ResolveAppealRequest$json = {
  '1': 'ResolveAppealRequest',
  '2': [
    {'1': 'enforcement_id', '3': 1, '4': 1, '5': 9, '10': 'enforcementId'},
    {
      '1': 'decision',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.moderation.v1.AppealDecision',
      '10': 'decision'
    },
    {'1': 'note', '3': 3, '4': 1, '5': 9, '10': 'note'},
  ],
};

/// Descriptor for `ResolveAppealRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveAppealRequestDescriptor = $convert.base64Decode(
    'ChRSZXNvbHZlQXBwZWFsUmVxdWVzdBIlCg5lbmZvcmNlbWVudF9pZBgBIAEoCVINZW5mb3JjZW'
    '1lbnRJZBJBCghkZWNpc2lvbhgCIAEoDjIlLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5BcHBlYWxE'
    'ZWNpc2lvblIIZGVjaXNpb24SEgoEbm90ZRgDIAEoCVIEbm90ZQ==');

@$core.Deprecated('Use resolveAppealResponseDescriptor instead')
const ResolveAppealResponse$json = {
  '1': 'ResolveAppealResponse',
  '2': [
    {
      '1': 'enforcement',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.moderation.v1.StaffEnforcement',
      '10': 'enforcement'
    },
  ],
};

/// Descriptor for `ResolveAppealResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveAppealResponseDescriptor = $convert.base64Decode(
    'ChVSZXNvbHZlQXBwZWFsUmVzcG9uc2USSQoLZW5mb3JjZW1lbnQYASABKAsyJy5kemVyb3RoLm'
    '1vZGVyYXRpb24udjEuU3RhZmZFbmZvcmNlbWVudFILZW5mb3JjZW1lbnQ=');

@$core.Deprecated('Use setContentLockdownRequestDescriptor instead')
const SetContentLockdownRequest$json = {
  '1': 'SetContentLockdownRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'post_id', '3': 2, '4': 1, '5': 9, '10': 'postId'},
    {'1': 'locked', '3': 3, '4': 1, '5': 8, '10': 'locked'},
    {'1': 'reason', '3': 4, '4': 1, '5': 9, '10': 'reason'},
    {'1': 'duration_hours', '3': 5, '4': 1, '5': 5, '10': 'durationHours'},
  ],
};

/// Descriptor for `SetContentLockdownRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setContentLockdownRequestDescriptor = $convert.base64Decode(
    'ChlTZXRDb250ZW50TG9ja2Rvd25SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSFwoHcG9zdF9pZBgCIAEoCVIGcG9zdElkEhYKBmxvY2tlZBgDIAEoCFIG'
    'bG9ja2VkEhYKBnJlYXNvbhgEIAEoCVIGcmVhc29uEiUKDmR1cmF0aW9uX2hvdXJzGAUgASgFUg'
    '1kdXJhdGlvbkhvdXJz');

@$core.Deprecated('Use setContentLockdownResponseDescriptor instead')
const SetContentLockdownResponse$json = {
  '1': 'SetContentLockdownResponse',
  '2': [
    {'1': 'locked', '3': 1, '4': 1, '5': 8, '10': 'locked'},
    {
      '1': 'expires_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `SetContentLockdownResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setContentLockdownResponseDescriptor =
    $convert.base64Decode(
        'ChpTZXRDb250ZW50TG9ja2Rvd25SZXNwb25zZRIWCgZsb2NrZWQYASABKAhSBmxvY2tlZBI5Cg'
        'pleHBpcmVzX2F0GAIgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJZXhwaXJlc0F0');

const $core.Map<$core.String, $core.dynamic> ModerationServiceBase$json = {
  '1': 'ModerationService',
  '2': [
    {
      '1': 'ReportContent',
      '2': '.dzeroth.moderation.v1.ReportContentRequest',
      '3': '.dzeroth.moderation.v1.ReportContentResponse'
    },
    {
      '1': 'GetMyEnforcements',
      '2': '.dzeroth.moderation.v1.GetMyEnforcementsRequest',
      '3': '.dzeroth.moderation.v1.GetMyEnforcementsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SubmitAppeal',
      '2': '.dzeroth.moderation.v1.SubmitAppealRequest',
      '3': '.dzeroth.moderation.v1.SubmitAppealResponse'
    },
  ],
};

@$core.Deprecated('Use moderationServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    ModerationServiceBase$messageJson = {
  '.dzeroth.moderation.v1.ReportContentRequest': ReportContentRequest$json,
  '.dzeroth.moderation.v1.ReportedMessageEdit': ReportedMessageEdit$json,
  '.dzeroth.moderation.v1.ReportContentResponse': ReportContentResponse$json,
  '.dzeroth.moderation.v1.GetMyEnforcementsRequest':
      GetMyEnforcementsRequest$json,
  '.dzeroth.moderation.v1.GetMyEnforcementsResponse':
      GetMyEnforcementsResponse$json,
  '.dzeroth.moderation.v1.Enforcement': Enforcement$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.moderation.v1.SubmitAppealRequest': SubmitAppealRequest$json,
  '.dzeroth.moderation.v1.SubmitAppealResponse': SubmitAppealResponse$json,
};

/// Descriptor for `ModerationService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List moderationServiceDescriptor = $convert.base64Decode(
    'ChFNb2RlcmF0aW9uU2VydmljZRJqCg1SZXBvcnRDb250ZW50EisuZHplcm90aC5tb2RlcmF0aW'
    '9uLnYxLlJlcG9ydENvbnRlbnRSZXF1ZXN0GiwuZHplcm90aC5tb2RlcmF0aW9uLnYxLlJlcG9y'
    'dENvbnRlbnRSZXNwb25zZRJ7ChFHZXRNeUVuZm9yY2VtZW50cxIvLmR6ZXJvdGgubW9kZXJhdG'
    'lvbi52MS5HZXRNeUVuZm9yY2VtZW50c1JlcXVlc3QaMC5kemVyb3RoLm1vZGVyYXRpb24udjEu'
    'R2V0TXlFbmZvcmNlbWVudHNSZXNwb25zZSIDkAIBEmcKDFN1Ym1pdEFwcGVhbBIqLmR6ZXJvdG'
    'gubW9kZXJhdGlvbi52MS5TdWJtaXRBcHBlYWxSZXF1ZXN0GisuZHplcm90aC5tb2RlcmF0aW9u'
    'LnYxLlN1Ym1pdEFwcGVhbFJlc3BvbnNl');

const $core.Map<$core.String, $core.dynamic> ModerationAdminServiceBase$json = {
  '1': 'ModerationAdminService',
  '2': [
    {
      '1': 'GetStaffRole',
      '2': '.dzeroth.moderation.v1.GetStaffRoleRequest',
      '3': '.dzeroth.moderation.v1.GetStaffRoleResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListCases',
      '2': '.dzeroth.moderation.v1.ListCasesRequest',
      '3': '.dzeroth.moderation.v1.ListCasesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetCase',
      '2': '.dzeroth.moderation.v1.GetCaseRequest',
      '3': '.dzeroth.moderation.v1.GetCaseResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ClaimCase',
      '2': '.dzeroth.moderation.v1.ClaimCaseRequest',
      '3': '.dzeroth.moderation.v1.ClaimCaseResponse'
    },
    {
      '1': 'ReleaseCase',
      '2': '.dzeroth.moderation.v1.ReleaseCaseRequest',
      '3': '.dzeroth.moderation.v1.ReleaseCaseResponse'
    },
    {
      '1': 'ResolveCase',
      '2': '.dzeroth.moderation.v1.ResolveCaseRequest',
      '3': '.dzeroth.moderation.v1.ResolveCaseResponse'
    },
    {
      '1': 'EnforceAccount',
      '2': '.dzeroth.moderation.v1.EnforceAccountRequest',
      '3': '.dzeroth.moderation.v1.EnforceAccountResponse'
    },
    {
      '1': 'ListAppeals',
      '2': '.dzeroth.moderation.v1.ListAppealsRequest',
      '3': '.dzeroth.moderation.v1.ListAppealsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ResolveAppeal',
      '2': '.dzeroth.moderation.v1.ResolveAppealRequest',
      '3': '.dzeroth.moderation.v1.ResolveAppealResponse'
    },
    {
      '1': 'SetContentLockdown',
      '2': '.dzeroth.moderation.v1.SetContentLockdownRequest',
      '3': '.dzeroth.moderation.v1.SetContentLockdownResponse'
    },
  ],
};

@$core.Deprecated('Use moderationAdminServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    ModerationAdminServiceBase$messageJson = {
  '.dzeroth.moderation.v1.GetStaffRoleRequest': GetStaffRoleRequest$json,
  '.dzeroth.moderation.v1.GetStaffRoleResponse': GetStaffRoleResponse$json,
  '.dzeroth.moderation.v1.ListCasesRequest': ListCasesRequest$json,
  '.dzeroth.moderation.v1.ListCasesResponse': ListCasesResponse$json,
  '.dzeroth.moderation.v1.ModerationCase': ModerationCase$json,
  '.dzeroth.moderation.v1.ReasonCount': ReasonCount$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.moderation.v1.ReportClusterSummary': ReportClusterSummary$json,
  '.dzeroth.moderation.v1.GetCaseRequest': GetCaseRequest$json,
  '.dzeroth.moderation.v1.GetCaseResponse': GetCaseResponse$json,
  '.dzeroth.moderation.v1.CaseReport': CaseReport$json,
  '.dzeroth.moderation.v1.CaseEvidence': CaseEvidence$json,
  '.dzeroth.moderation.v1.EvidenceField': EvidenceField$json,
  '.dzeroth.moderation.v1.CaseMessageEdit': CaseMessageEdit$json,
  '.dzeroth.moderation.v1.AuditTrailEntry': AuditTrailEntry$json,
  '.dzeroth.moderation.v1.AccountHistoryEntry': AccountHistoryEntry$json,
  '.dzeroth.moderation.v1.ClaimCaseRequest': ClaimCaseRequest$json,
  '.dzeroth.moderation.v1.ClaimCaseResponse': ClaimCaseResponse$json,
  '.dzeroth.moderation.v1.ReleaseCaseRequest': ReleaseCaseRequest$json,
  '.dzeroth.moderation.v1.ReleaseCaseResponse': ReleaseCaseResponse$json,
  '.dzeroth.moderation.v1.ResolveCaseRequest': ResolveCaseRequest$json,
  '.dzeroth.moderation.v1.ResolveCaseResponse': ResolveCaseResponse$json,
  '.dzeroth.moderation.v1.EnforceAccountRequest': EnforceAccountRequest$json,
  '.dzeroth.moderation.v1.EnforceAccountResponse': EnforceAccountResponse$json,
  '.dzeroth.moderation.v1.StaffEnforcement': StaffEnforcement$json,
  '.dzeroth.moderation.v1.Enforcement': Enforcement$json,
  '.dzeroth.moderation.v1.ListAppealsRequest': ListAppealsRequest$json,
  '.dzeroth.moderation.v1.ListAppealsResponse': ListAppealsResponse$json,
  '.dzeroth.moderation.v1.ResolveAppealRequest': ResolveAppealRequest$json,
  '.dzeroth.moderation.v1.ResolveAppealResponse': ResolveAppealResponse$json,
  '.dzeroth.moderation.v1.SetContentLockdownRequest':
      SetContentLockdownRequest$json,
  '.dzeroth.moderation.v1.SetContentLockdownResponse':
      SetContentLockdownResponse$json,
};

/// Descriptor for `ModerationAdminService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List moderationAdminServiceDescriptor = $convert.base64Decode(
    'ChZNb2RlcmF0aW9uQWRtaW5TZXJ2aWNlEmwKDEdldFN0YWZmUm9sZRIqLmR6ZXJvdGgubW9kZX'
    'JhdGlvbi52MS5HZXRTdGFmZlJvbGVSZXF1ZXN0GisuZHplcm90aC5tb2RlcmF0aW9uLnYxLkdl'
    'dFN0YWZmUm9sZVJlc3BvbnNlIgOQAgESYwoJTGlzdENhc2VzEicuZHplcm90aC5tb2RlcmF0aW'
    '9uLnYxLkxpc3RDYXNlc1JlcXVlc3QaKC5kemVyb3RoLm1vZGVyYXRpb24udjEuTGlzdENhc2Vz'
    'UmVzcG9uc2UiA5ACARJdCgdHZXRDYXNlEiUuZHplcm90aC5tb2RlcmF0aW9uLnYxLkdldENhc2'
    'VSZXF1ZXN0GiYuZHplcm90aC5tb2RlcmF0aW9uLnYxLkdldENhc2VSZXNwb25zZSIDkAIBEl4K'
    'CUNsYWltQ2FzZRInLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5DbGFpbUNhc2VSZXF1ZXN0GiguZH'
    'plcm90aC5tb2RlcmF0aW9uLnYxLkNsYWltQ2FzZVJlc3BvbnNlEmQKC1JlbGVhc2VDYXNlEiku'
    'ZHplcm90aC5tb2RlcmF0aW9uLnYxLlJlbGVhc2VDYXNlUmVxdWVzdBoqLmR6ZXJvdGgubW9kZX'
    'JhdGlvbi52MS5SZWxlYXNlQ2FzZVJlc3BvbnNlEmQKC1Jlc29sdmVDYXNlEikuZHplcm90aC5t'
    'b2RlcmF0aW9uLnYxLlJlc29sdmVDYXNlUmVxdWVzdBoqLmR6ZXJvdGgubW9kZXJhdGlvbi52MS'
    '5SZXNvbHZlQ2FzZVJlc3BvbnNlEm0KDkVuZm9yY2VBY2NvdW50EiwuZHplcm90aC5tb2RlcmF0'
    'aW9uLnYxLkVuZm9yY2VBY2NvdW50UmVxdWVzdBotLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5Fbm'
    'ZvcmNlQWNjb3VudFJlc3BvbnNlEmkKC0xpc3RBcHBlYWxzEikuZHplcm90aC5tb2RlcmF0aW9u'
    'LnYxLkxpc3RBcHBlYWxzUmVxdWVzdBoqLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5MaXN0QXBwZW'
    'Fsc1Jlc3BvbnNlIgOQAgESagoNUmVzb2x2ZUFwcGVhbBIrLmR6ZXJvdGgubW9kZXJhdGlvbi52'
    'MS5SZXNvbHZlQXBwZWFsUmVxdWVzdBosLmR6ZXJvdGgubW9kZXJhdGlvbi52MS5SZXNvbHZlQX'
    'BwZWFsUmVzcG9uc2USeQoSU2V0Q29udGVudExvY2tkb3duEjAuZHplcm90aC5tb2RlcmF0aW9u'
    'LnYxLlNldENvbnRlbnRMb2NrZG93blJlcXVlc3QaMS5kemVyb3RoLm1vZGVyYXRpb24udjEuU2'
    'V0Q29udGVudExvY2tkb3duUmVzcG9uc2U=');
