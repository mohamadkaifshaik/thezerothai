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
  ],
};

/// Descriptor for `ReportTargetType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List reportTargetTypeDescriptor = $convert.base64Decode(
    'ChBSZXBvcnRUYXJnZXRUeXBlEiIKHlJFUE9SVF9UQVJHRVRfVFlQRV9VTlNQRUNJRklFRBAAEh'
    'sKF1JFUE9SVF9UQVJHRVRfVFlQRV9QT1NUEAESHgoaUkVQT1JUX1RBUkdFVF9UWVBFX0FDQ09V'
    'TlQQAhIeChpSRVBPUlRfVEFSR0VUX1RZUEVfTUVTU0FHRRADEhsKF1JFUE9SVF9UQVJHRVRfVF'
    'lQRV9MSVNUEAQSIAocUkVQT1JUX1RBUkdFVF9UWVBFX0NPTU1VTklUWRAFEh0KGVJFUE9SVF9U'
    'QVJHRVRfVFlQRV9CRUFDT04QBg==');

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
  ],
};

/// Descriptor for `ReportReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List reportReasonDescriptor = $convert.base64Decode(
    'CgxSZXBvcnRSZWFzb24SHQoZUkVQT1JUX1JFQVNPTl9VTlNQRUNJRklFRBAAEhYKElJFUE9SVF'
    '9SRUFTT05fU1BBTRABEhwKGFJFUE9SVF9SRUFTT05fSEFSQVNTTUVOVBACEhYKElJFUE9SVF9S'
    'RUFTT05fSEFURRADEhoKFlJFUE9SVF9SRUFTT05fVklPTEVOQ0UQBBIYChRSRVBPUlRfUkVBU0'
    '9OX1NFWFVBTBAFEhsKF1JFUE9SVF9SRUFTT05fU0VMRl9IQVJNEAYSGQoVUkVQT1JUX1JFQVNP'
    'Tl9JTExFR0FMEAcSHwobUkVQT1JUX1JFQVNPTl9JTVBFUlNPTkFUSU9OEAgSFwoTUkVQT1JUX1'
    'JFQVNPTl9PVEhFUhAJ');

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
  ],
};

/// Descriptor for `CaseAction`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List caseActionDescriptor = $convert.base64Decode(
    'CgpDYXNlQWN0aW9uEhsKF0NBU0VfQUNUSU9OX1VOU1BFQ0lGSUVEEAASFwoTQ0FTRV9BQ1RJT0'
    '5fRElTTUlTUxABEiAKHENBU0VfQUNUSU9OX1RBS0VET1dOX0NPTlRFTlQQAg==');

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
  ],
};

/// Descriptor for `ReportContentRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reportContentRequestDescriptor = $convert.base64Decode(
    'ChRSZXBvcnRDb250ZW50UmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EkgKC3RhcmdldF90eXBlGAIgASgOMicuZHplcm90aC5tb2RlcmF0aW9uLnYxLlJl'
    'cG9ydFRhcmdldFR5cGVSCnRhcmdldFR5cGUSIQoJdGFyZ2V0X2lkGAMgASgJQgTo4BgCUgh0YX'
    'JnZXRJZBI7CgZyZWFzb24YBCABKA4yIy5kemVyb3RoLm1vZGVyYXRpb24udjEuUmVwb3J0UmVh'
    'c29uUgZyZWFzb24SEgoEbm90ZRgFIAEoCVIEbm90ZRInCg9tZXNzYWdlX3BheWxvYWQYBiABKA'
    'xSDm1lc3NhZ2VQYXlsb2Fk');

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
    'Z29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKcmVzb2x2ZWRBdA==');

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
  ],
};

/// Descriptor for `CaseEvidence`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List caseEvidenceDescriptor = $convert.base64Decode(
    'CgxDYXNlRXZpZGVuY2USPAoGZmllbGRzGAEgAygLMiQuZHplcm90aC5tb2RlcmF0aW9uLnYxLk'
    'V2aWRlbmNlRmllbGRSBmZpZWxkcxIbCgltZWRpYV9pZHMYAiADKAlSCG1lZGlhSWRzEisKEW1l'
    'c3NhZ2VfZW5jcnlwdGVkGAMgASgIUhBtZXNzYWdlRW5jcnlwdGVkEikKEG1lc3NhZ2VfdmVyaW'
    'ZpZWQYBCABKAhSD21lc3NhZ2VWZXJpZmllZBIhCgx0ZXh0X2V4cGlyZWQYBSABKAhSC3RleHRF'
    'eHBpcmVk');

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
  ],
};

/// Descriptor for `GetCaseResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCaseResponseDescriptor = $convert.base64Decode(
    'Cg9HZXRDYXNlUmVzcG9uc2USOQoEY2FzZRgBIAEoCzIlLmR6ZXJvdGgubW9kZXJhdGlvbi52MS'
    '5Nb2RlcmF0aW9uQ2FzZVIEY2FzZRI7CgdyZXBvcnRzGAIgAygLMiEuZHplcm90aC5tb2RlcmF0'
    'aW9uLnYxLkNhc2VSZXBvcnRSB3JlcG9ydHMSPwoIZXZpZGVuY2UYAyABKAsyIy5kemVyb3RoLm'
    '1vZGVyYXRpb24udjEuQ2FzZUV2aWRlbmNlUghldmlkZW5jZRI8CgVhdWRpdBgEIAMoCzImLmR6'
    'ZXJvdGgubW9kZXJhdGlvbi52MS5BdWRpdFRyYWlsRW50cnlSBWF1ZGl0');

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

const $core.Map<$core.String, $core.dynamic> ModerationServiceBase$json = {
  '1': 'ModerationService',
  '2': [
    {
      '1': 'ReportContent',
      '2': '.dzeroth.moderation.v1.ReportContentRequest',
      '3': '.dzeroth.moderation.v1.ReportContentResponse'
    },
  ],
};

@$core.Deprecated('Use moderationServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    ModerationServiceBase$messageJson = {
  '.dzeroth.moderation.v1.ReportContentRequest': ReportContentRequest$json,
  '.dzeroth.moderation.v1.ReportContentResponse': ReportContentResponse$json,
};

/// Descriptor for `ModerationService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List moderationServiceDescriptor = $convert.base64Decode(
    'ChFNb2RlcmF0aW9uU2VydmljZRJqCg1SZXBvcnRDb250ZW50EisuZHplcm90aC5tb2RlcmF0aW'
    '9uLnYxLlJlcG9ydENvbnRlbnRSZXF1ZXN0GiwuZHplcm90aC5tb2RlcmF0aW9uLnYxLlJlcG9y'
    'dENvbnRlbnRSZXNwb25zZQ==');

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
  '.dzeroth.moderation.v1.GetCaseRequest': GetCaseRequest$json,
  '.dzeroth.moderation.v1.GetCaseResponse': GetCaseResponse$json,
  '.dzeroth.moderation.v1.CaseReport': CaseReport$json,
  '.dzeroth.moderation.v1.CaseEvidence': CaseEvidence$json,
  '.dzeroth.moderation.v1.EvidenceField': EvidenceField$json,
  '.dzeroth.moderation.v1.AuditTrailEntry': AuditTrailEntry$json,
  '.dzeroth.moderation.v1.ClaimCaseRequest': ClaimCaseRequest$json,
  '.dzeroth.moderation.v1.ClaimCaseResponse': ClaimCaseResponse$json,
  '.dzeroth.moderation.v1.ReleaseCaseRequest': ReleaseCaseRequest$json,
  '.dzeroth.moderation.v1.ReleaseCaseResponse': ReleaseCaseResponse$json,
  '.dzeroth.moderation.v1.ResolveCaseRequest': ResolveCaseRequest$json,
  '.dzeroth.moderation.v1.ResolveCaseResponse': ResolveCaseResponse$json,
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
    '5SZXNvbHZlQ2FzZVJlc3BvbnNl');
