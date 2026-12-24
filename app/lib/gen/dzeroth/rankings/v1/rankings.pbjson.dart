// This is a generated file - do not edit.
//
// Generated from dzeroth/rankings/v1/rankings.proto.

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

@$core.Deprecated('Use rankingScopeDescriptor instead')
const RankingScope$json = {
  '1': 'RankingScope',
  '2': [
    {'1': 'RANKING_SCOPE_UNSPECIFIED', '2': 0},
    {'1': 'RANKING_SCOPE_CITY', '2': 1},
    {
      '1': 'RANKING_SCOPE_DISTRICT',
      '2': 1,
      '3': {'1': true},
    },
    {'1': 'RANKING_SCOPE_STATE', '2': 2},
    {'1': 'RANKING_SCOPE_COUNTRY', '2': 3},
    {'1': 'RANKING_SCOPE_GLOBAL', '2': 4},
  ],
  '3': {'2': true},
};

/// Descriptor for `RankingScope`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List rankingScopeDescriptor = $convert.base64Decode(
    'CgxSYW5raW5nU2NvcGUSHQoZUkFOS0lOR19TQ09QRV9VTlNQRUNJRklFRBAAEhYKElJBTktJTk'
    'dfU0NPUEVfQ0lUWRABEh4KFlJBTktJTkdfU0NPUEVfRElTVFJJQ1QQARoCCAESFwoTUkFOS0lO'
    'R19TQ09QRV9TVEFURRACEhkKFVJBTktJTkdfU0NPUEVfQ09VTlRSWRADEhgKFFJBTktJTkdfU0'
    'NPUEVfR0xPQkFMEAQaAhAB');

@$core.Deprecated('Use rankingWindowDescriptor instead')
const RankingWindow$json = {
  '1': 'RankingWindow',
  '2': [
    {'1': 'RANKING_WINDOW_UNSPECIFIED', '2': 0},
    {'1': 'RANKING_WINDOW_WEEK', '2': 1},
    {'1': 'RANKING_WINDOW_MONTH', '2': 2},
  ],
};

/// Descriptor for `RankingWindow`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List rankingWindowDescriptor = $convert.base64Decode(
    'Cg1SYW5raW5nV2luZG93Eh4KGlJBTktJTkdfV0lORE9XX1VOU1BFQ0lGSUVEEAASFwoTUkFOS0'
    'lOR19XSU5ET1dfV0VFSxABEhgKFFJBTktJTkdfV0lORE9XX01PTlRIEAI=');

@$core.Deprecated('Use rankingCategoryDescriptor instead')
const RankingCategory$json = {
  '1': 'RankingCategory',
  '2': [
    {'1': 'RANKING_CATEGORY_UNSPECIFIED', '2': 0},
    {'1': 'RANKING_CATEGORY_ALL', '2': 1},
    {'1': 'RANKING_CATEGORY_PLANS', '2': 2},
    {'1': 'RANKING_CATEGORY_VIDEOS', '2': 3},
    {'1': 'RANKING_CATEGORY_ARTICLES', '2': 4},
    {'1': 'RANKING_CATEGORY_POSTS', '2': 5},
  ],
};

/// Descriptor for `RankingCategory`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List rankingCategoryDescriptor = $convert.base64Decode(
    'Cg9SYW5raW5nQ2F0ZWdvcnkSIAocUkFOS0lOR19DQVRFR09SWV9VTlNQRUNJRklFRBAAEhgKFF'
    'JBTktJTkdfQ0FURUdPUllfQUxMEAESGgoWUkFOS0lOR19DQVRFR09SWV9QTEFOUxACEhsKF1JB'
    'TktJTkdfQ0FURUdPUllfVklERU9TEAMSHQoZUkFOS0lOR19DQVRFR09SWV9BUlRJQ0xFUxAEEh'
    'oKFlJBTktJTkdfQ0FURUdPUllfUE9TVFMQBQ==');

@$core.Deprecated('Use contentSignalKindDescriptor instead')
const ContentSignalKind$json = {
  '1': 'ContentSignalKind',
  '2': [
    {'1': 'CONTENT_SIGNAL_KIND_UNSPECIFIED', '2': 0},
    {'1': 'CONTENT_SIGNAL_KIND_VIDEO_WATCH_COMPLETE', '2': 1},
    {'1': 'CONTENT_SIGNAL_KIND_ARTICLE_READ_DWELL', '2': 2},
  ],
};

/// Descriptor for `ContentSignalKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List contentSignalKindDescriptor = $convert.base64Decode(
    'ChFDb250ZW50U2lnbmFsS2luZBIjCh9DT05URU5UX1NJR05BTF9LSU5EX1VOU1BFQ0lGSUVEEA'
    'ASLAooQ09OVEVOVF9TSUdOQUxfS0lORF9WSURFT19XQVRDSF9DT01QTEVURRABEioKJkNPTlRF'
    'TlRfU0lHTkFMX0tJTkRfQVJUSUNMRV9SRUFEX0RXRUxMEAI=');

@$core.Deprecated('Use scoreBreakdownDescriptor instead')
const ScoreBreakdown$json = {
  '1': 'ScoreBreakdown',
  '2': [
    {'1': 'plans_points', '3': 1, '4': 1, '5': 3, '10': 'plansPoints'},
    {'1': 'videos_points', '3': 2, '4': 1, '5': 3, '10': 'videosPoints'},
    {'1': 'articles_points', '3': 3, '4': 1, '5': 3, '10': 'articlesPoints'},
    {'1': 'posts_points', '3': 4, '4': 1, '5': 3, '10': 'postsPoints'},
    {'1': 'total_points', '3': 5, '4': 1, '5': 3, '10': 'totalPoints'},
    {'1': 'plans_count', '3': 6, '4': 1, '5': 3, '10': 'plansCount'},
    {'1': 'videos_count', '3': 7, '4': 1, '5': 3, '10': 'videosCount'},
    {'1': 'articles_count', '3': 8, '4': 1, '5': 3, '10': 'articlesCount'},
    {'1': 'posts_count', '3': 9, '4': 1, '5': 3, '10': 'postsCount'},
  ],
};

/// Descriptor for `ScoreBreakdown`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scoreBreakdownDescriptor = $convert.base64Decode(
    'Cg5TY29yZUJyZWFrZG93bhIhCgxwbGFuc19wb2ludHMYASABKANSC3BsYW5zUG9pbnRzEiMKDX'
    'ZpZGVvc19wb2ludHMYAiABKANSDHZpZGVvc1BvaW50cxInCg9hcnRpY2xlc19wb2ludHMYAyAB'
    'KANSDmFydGljbGVzUG9pbnRzEiEKDHBvc3RzX3BvaW50cxgEIAEoA1ILcG9zdHNQb2ludHMSIQ'
    'oMdG90YWxfcG9pbnRzGAUgASgDUgt0b3RhbFBvaW50cxIfCgtwbGFuc19jb3VudBgGIAEoA1IK'
    'cGxhbnNDb3VudBIhCgx2aWRlb3NfY291bnQYByABKANSC3ZpZGVvc0NvdW50EiUKDmFydGljbG'
    'VzX2NvdW50GAggASgDUg1hcnRpY2xlc0NvdW50Eh8KC3Bvc3RzX2NvdW50GAkgASgDUgpwb3N0'
    'c0NvdW50');

@$core.Deprecated('Use activePlanPreviewDescriptor instead')
const ActivePlanPreview$json = {
  '1': 'ActivePlanPreview',
  '2': [
    {'1': 'beacon_id', '3': 1, '4': 1, '5': 9, '10': 'beaconId'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'venue', '3': 3, '4': 1, '5': 9, '10': 'venue'},
    {
      '1': 'start_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'startAt'
    },
  ],
};

/// Descriptor for `ActivePlanPreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List activePlanPreviewDescriptor = $convert.base64Decode(
    'ChFBY3RpdmVQbGFuUHJldmlldxIbCgliZWFjb25faWQYASABKAlSCGJlYWNvbklkEhQKBXRpdG'
    'xlGAIgASgJUgV0aXRsZRIUCgV2ZW51ZRgDIAEoCVIFdmVudWUSNQoIc3RhcnRfYXQYBCABKAsy'
    'Gi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgdzdGFydEF0');

@$core.Deprecated('Use leaderboardEntryDescriptor instead')
const LeaderboardEntry$json = {
  '1': 'LeaderboardEntry',
  '2': [
    {'1': 'rank', '3': 1, '4': 1, '5': 5, '10': 'rank'},
    {'1': 'previous_rank', '3': 2, '4': 1, '5': 5, '10': 'previousRank'},
    {
      '1': 'user',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'user'
    },
    {'1': 'primary_strength', '3': 4, '4': 1, '5': 9, '10': 'primaryStrength'},
    {'1': 'total_points', '3': 5, '4': 1, '5': 3, '10': 'totalPoints'},
    {
      '1': 'breakdown',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ScoreBreakdown',
      '10': 'breakdown'
    },
    {
      '1': 'active_plan',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ActivePlanPreview',
      '10': 'activePlan'
    },
  ],
};

/// Descriptor for `LeaderboardEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List leaderboardEntryDescriptor = $convert.base64Decode(
    'ChBMZWFkZXJib2FyZEVudHJ5EhIKBHJhbmsYASABKAVSBHJhbmsSIwoNcHJldmlvdXNfcmFuax'
    'gCIAEoBVIMcHJldmlvdXNSYW5rEjUKBHVzZXIYAyABKAsyIS5kemVyb3RoLmNvbW1vbi52MS5B'
    'dXRob3JTbmFwc2hvdFIEdXNlchIpChBwcmltYXJ5X3N0cmVuZ3RoGAQgASgJUg9wcmltYXJ5U3'
    'RyZW5ndGgSIQoMdG90YWxfcG9pbnRzGAUgASgDUgt0b3RhbFBvaW50cxJBCglicmVha2Rvd24Y'
    'BiABKAsyIy5kemVyb3RoLnJhbmtpbmdzLnYxLlNjb3JlQnJlYWtkb3duUglicmVha2Rvd24SRw'
    'oLYWN0aXZlX3BsYW4YByABKAsyJi5kemVyb3RoLnJhbmtpbmdzLnYxLkFjdGl2ZVBsYW5QcmV2'
    'aWV3UgphY3RpdmVQbGFu');

@$core.Deprecated('Use viewerRankDescriptor instead')
const ViewerRank$json = {
  '1': 'ViewerRank',
  '2': [
    {'1': 'opted_in', '3': 1, '4': 1, '5': 8, '10': 'optedIn'},
    {'1': 'rank', '3': 2, '4': 1, '5': 5, '10': 'rank'},
    {'1': 'total_points', '3': 3, '4': 1, '5': 3, '10': 'totalPoints'},
    {'1': 'points_to_top_10', '3': 4, '4': 1, '5': 3, '10': 'pointsToTop10'},
    {'1': 'geo_code', '3': 5, '4': 1, '5': 9, '10': 'geoCode'},
    {'1': 'region_label', '3': 6, '4': 1, '5': 9, '10': 'regionLabel'},
    {'1': 'suggested_city_id', '3': 7, '4': 1, '5': 9, '10': 'suggestedCityId'},
    {
      '1': 'suggested_city_name',
      '3': 8,
      '4': 1,
      '5': 9,
      '10': 'suggestedCityName'
    },
    {
      '1': 'geo_cooldown_until',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'geoCooldownUntil'
    },
    {
      '1': 'breakdown',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ScoreBreakdown',
      '10': 'breakdown'
    },
    {
      '1': 'grace_until',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'graceUntil'
    },
    {'1': 'points_to_next', '3': 12, '4': 1, '5': 3, '10': 'pointsToNext'},
    {'1': 'next_rank', '3': 13, '4': 1, '5': 5, '10': 'nextRank'},
  ],
};

/// Descriptor for `ViewerRank`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List viewerRankDescriptor = $convert.base64Decode(
    'CgpWaWV3ZXJSYW5rEhkKCG9wdGVkX2luGAEgASgIUgdvcHRlZEluEhIKBHJhbmsYAiABKAVSBH'
    'JhbmsSIQoMdG90YWxfcG9pbnRzGAMgASgDUgt0b3RhbFBvaW50cxInChBwb2ludHNfdG9fdG9w'
    'XzEwGAQgASgDUg1wb2ludHNUb1RvcDEwEhkKCGdlb19jb2RlGAUgASgJUgdnZW9Db2RlEiEKDH'
    'JlZ2lvbl9sYWJlbBgGIAEoCVILcmVnaW9uTGFiZWwSKgoRc3VnZ2VzdGVkX2NpdHlfaWQYByAB'
    'KAlSD3N1Z2dlc3RlZENpdHlJZBIuChNzdWdnZXN0ZWRfY2l0eV9uYW1lGAggASgJUhFzdWdnZX'
    'N0ZWRDaXR5TmFtZRJIChJnZW9fY29vbGRvd25fdW50aWwYCSABKAsyGi5nb29nbGUucHJvdG9i'
    'dWYuVGltZXN0YW1wUhBnZW9Db29sZG93blVudGlsEkEKCWJyZWFrZG93bhgKIAEoCzIjLmR6ZX'
    'JvdGgucmFua2luZ3MudjEuU2NvcmVCcmVha2Rvd25SCWJyZWFrZG93bhI7CgtncmFjZV91bnRp'
    'bBgLIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCmdyYWNlVW50aWwSJAoOcG9pbn'
    'RzX3RvX25leHQYDCABKANSDHBvaW50c1RvTmV4dBIbCgluZXh0X3JhbmsYDSABKAVSCG5leHRS'
    'YW5r');

@$core.Deprecated('Use getLeaderboardRequestDescriptor instead')
const GetLeaderboardRequest$json = {
  '1': 'GetLeaderboardRequest',
  '2': [
    {
      '1': 'scope',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingScope',
      '10': 'scope'
    },
    {'1': 'geo_code', '3': 2, '4': 1, '5': 9, '10': 'geoCode'},
    {
      '1': 'window',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingWindow',
      '10': 'window'
    },
    {
      '1': 'category',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingCategory',
      '10': 'category'
    },
  ],
};

/// Descriptor for `GetLeaderboardRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getLeaderboardRequestDescriptor = $convert.base64Decode(
    'ChVHZXRMZWFkZXJib2FyZFJlcXVlc3QSNwoFc2NvcGUYASABKA4yIS5kemVyb3RoLnJhbmtpbm'
    'dzLnYxLlJhbmtpbmdTY29wZVIFc2NvcGUSGQoIZ2VvX2NvZGUYAiABKAlSB2dlb0NvZGUSOgoG'
    'd2luZG93GAMgASgOMiIuZHplcm90aC5yYW5raW5ncy52MS5SYW5raW5nV2luZG93UgZ3aW5kb3'
    'cSQAoIY2F0ZWdvcnkYBCABKA4yJC5kemVyb3RoLnJhbmtpbmdzLnYxLlJhbmtpbmdDYXRlZ29y'
    'eVIIY2F0ZWdvcnk=');

@$core.Deprecated('Use getLeaderboardResponseDescriptor instead')
const GetLeaderboardResponse$json = {
  '1': 'GetLeaderboardResponse',
  '2': [
    {
      '1': 'scope',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingScope',
      '10': 'scope'
    },
    {'1': 'geo_code', '3': 2, '4': 1, '5': 9, '10': 'geoCode'},
    {'1': 'region_label', '3': 3, '4': 1, '5': 9, '10': 'regionLabel'},
    {
      '1': 'window',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingWindow',
      '10': 'window'
    },
    {
      '1': 'category',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingCategory',
      '10': 'category'
    },
    {
      '1': 'entries',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.rankings.v1.LeaderboardEntry',
      '10': 'entries'
    },
    {
      '1': 'viewer_rank',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ViewerRank',
      '10': 'viewerRank'
    },
    {
      '1': 'updated_at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
    {
      '1': 'next_refresh_at',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'nextRefreshAt'
    },
    {'1': 'scored_creators', '3': 10, '4': 1, '5': 5, '10': 'scoredCreators'},
    {'1': 'min_creators', '3': 11, '4': 1, '5': 5, '10': 'minCreators'},
    {'1': 'snapshot_id', '3': 12, '4': 1, '5': 9, '10': 'snapshotId'},
    {
      '1': 'computed_at',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'computedAt'
    },
    {
      '1': 'score_policy_version',
      '3': 14,
      '4': 1,
      '5': 5,
      '10': 'scorePolicyVersion'
    },
    {'1': 'is_stale', '3': 15, '4': 1, '5': 8, '10': 'isStale'},
  ],
};

/// Descriptor for `GetLeaderboardResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getLeaderboardResponseDescriptor = $convert.base64Decode(
    'ChZHZXRMZWFkZXJib2FyZFJlc3BvbnNlEjcKBXNjb3BlGAEgASgOMiEuZHplcm90aC5yYW5raW'
    '5ncy52MS5SYW5raW5nU2NvcGVSBXNjb3BlEhkKCGdlb19jb2RlGAIgASgJUgdnZW9Db2RlEiEK'
    'DHJlZ2lvbl9sYWJlbBgDIAEoCVILcmVnaW9uTGFiZWwSOgoGd2luZG93GAQgASgOMiIuZHplcm'
    '90aC5yYW5raW5ncy52MS5SYW5raW5nV2luZG93UgZ3aW5kb3cSQAoIY2F0ZWdvcnkYBSABKA4y'
    'JC5kemVyb3RoLnJhbmtpbmdzLnYxLlJhbmtpbmdDYXRlZ29yeVIIY2F0ZWdvcnkSPwoHZW50cm'
    'llcxgGIAMoCzIlLmR6ZXJvdGgucmFua2luZ3MudjEuTGVhZGVyYm9hcmRFbnRyeVIHZW50cmll'
    'cxJACgt2aWV3ZXJfcmFuaxgHIAEoCzIfLmR6ZXJvdGgucmFua2luZ3MudjEuVmlld2VyUmFua1'
    'IKdmlld2VyUmFuaxI5Cgp1cGRhdGVkX2F0GAggASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVz'
    'dGFtcFIJdXBkYXRlZEF0EkIKD25leHRfcmVmcmVzaF9hdBgJIAEoCzIaLmdvb2dsZS5wcm90b2'
    'J1Zi5UaW1lc3RhbXBSDW5leHRSZWZyZXNoQXQSJwoPc2NvcmVkX2NyZWF0b3JzGAogASgFUg5z'
    'Y29yZWRDcmVhdG9ycxIhCgxtaW5fY3JlYXRvcnMYCyABKAVSC21pbkNyZWF0b3JzEh8KC3NuYX'
    'BzaG90X2lkGAwgASgJUgpzbmFwc2hvdElkEjsKC2NvbXB1dGVkX2F0GA0gASgLMhouZ29vZ2xl'
    'LnByb3RvYnVmLlRpbWVzdGFtcFIKY29tcHV0ZWRBdBIwChRzY29yZV9wb2xpY3lfdmVyc2lvbh'
    'gOIAEoBVISc2NvcmVQb2xpY3lWZXJzaW9uEhkKCGlzX3N0YWxlGA8gASgIUgdpc1N0YWxl');

@$core.Deprecated('Use getCreatorBreakdownRequestDescriptor instead')
const GetCreatorBreakdownRequest$json = {
  '1': 'GetCreatorBreakdownRequest',
  '2': [
    {
      '1': 'creator_user_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'creatorUserId'
    },
    {
      '1': 'window',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.RankingWindow',
      '10': 'window'
    },
  ],
};

/// Descriptor for `GetCreatorBreakdownRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCreatorBreakdownRequestDescriptor =
    $convert.base64Decode(
        'ChpHZXRDcmVhdG9yQnJlYWtkb3duUmVxdWVzdBIsCg9jcmVhdG9yX3VzZXJfaWQYASABKAlCBO'
        'jgGAFSDWNyZWF0b3JVc2VySWQSOgoGd2luZG93GAIgASgOMiIuZHplcm90aC5yYW5raW5ncy52'
        'MS5SYW5raW5nV2luZG93UgZ3aW5kb3c=');

@$core.Deprecated('Use getCreatorBreakdownResponseDescriptor instead')
const GetCreatorBreakdownResponse$json = {
  '1': 'GetCreatorBreakdownResponse',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'user'
    },
    {'1': 'primary_strength', '3': 2, '4': 1, '5': 9, '10': 'primaryStrength'},
    {
      '1': 'breakdown',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ScoreBreakdown',
      '10': 'breakdown'
    },
    {
      '1': 'active_plan',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ActivePlanPreview',
      '10': 'activePlan'
    },
    {'1': 'region_label', '3': 5, '4': 1, '5': 9, '10': 'regionLabel'},
    {'1': 'rank', '3': 6, '4': 1, '5': 5, '10': 'rank'},
    {
      '1': 'weeks',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.rankings.v1.WeekPlace',
      '10': 'weeks'
    },
  ],
};

/// Descriptor for `GetCreatorBreakdownResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getCreatorBreakdownResponseDescriptor = $convert.base64Decode(
    'ChtHZXRDcmVhdG9yQnJlYWtkb3duUmVzcG9uc2USNQoEdXNlchgBIAEoCzIhLmR6ZXJvdGguY2'
    '9tbW9uLnYxLkF1dGhvclNuYXBzaG90UgR1c2VyEikKEHByaW1hcnlfc3RyZW5ndGgYAiABKAlS'
    'D3ByaW1hcnlTdHJlbmd0aBJBCglicmVha2Rvd24YAyABKAsyIy5kemVyb3RoLnJhbmtpbmdzLn'
    'YxLlNjb3JlQnJlYWtkb3duUglicmVha2Rvd24SRwoLYWN0aXZlX3BsYW4YBCABKAsyJi5kemVy'
    'b3RoLnJhbmtpbmdzLnYxLkFjdGl2ZVBsYW5QcmV2aWV3UgphY3RpdmVQbGFuEiEKDHJlZ2lvbl'
    '9sYWJlbBgFIAEoCVILcmVnaW9uTGFiZWwSEgoEcmFuaxgGIAEoBVIEcmFuaxI0CgV3ZWVrcxgH'
    'IAMoCzIeLmR6ZXJvdGgucmFua2luZ3MudjEuV2Vla1BsYWNlUgV3ZWVrcw==');

@$core.Deprecated('Use weekPlaceDescriptor instead')
const WeekPlace$json = {
  '1': 'WeekPlace',
  '2': [
    {'1': 'week', '3': 1, '4': 1, '5': 9, '10': 'week'},
    {'1': 'rank', '3': 2, '4': 1, '5': 5, '10': 'rank'},
  ],
};

/// Descriptor for `WeekPlace`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List weekPlaceDescriptor = $convert.base64Decode(
    'CglXZWVrUGxhY2USEgoEd2VlaxgBIAEoCVIEd2VlaxISCgRyYW5rGAIgASgFUgRyYW5r');

@$core.Deprecated('Use setRankingRegionRequestDescriptor instead')
const SetRankingRegionRequest$json = {
  '1': 'SetRankingRegionRequest',
  '2': [
    {'1': 'area_id', '3': 1, '4': 1, '5': 9, '10': 'areaId'},
    {'1': 'idempotency_key', '3': 2, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `SetRankingRegionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setRankingRegionRequestDescriptor =
    $convert.base64Decode(
        'ChdTZXRSYW5raW5nUmVnaW9uUmVxdWVzdBIXCgdhcmVhX2lkGAEgASgJUgZhcmVhSWQSJwoPaW'
        'RlbXBvdGVuY3lfa2V5GAIgASgJUg5pZGVtcG90ZW5jeUtleQ==');

@$core.Deprecated('Use setRankingRegionResponseDescriptor instead')
const SetRankingRegionResponse$json = {
  '1': 'SetRankingRegionResponse',
  '2': [
    {
      '1': 'viewer_rank',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ViewerRank',
      '10': 'viewerRank'
    },
  ],
};

/// Descriptor for `SetRankingRegionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setRankingRegionResponseDescriptor =
    $convert.base64Decode(
        'ChhTZXRSYW5raW5nUmVnaW9uUmVzcG9uc2USQAoLdmlld2VyX3JhbmsYASABKAsyHy5kemVyb3'
        'RoLnJhbmtpbmdzLnYxLlZpZXdlclJhbmtSCnZpZXdlclJhbms=');

@$core.Deprecated('Use clearRankingRegionRequestDescriptor instead')
const ClearRankingRegionRequest$json = {
  '1': 'ClearRankingRegionRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `ClearRankingRegionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearRankingRegionRequestDescriptor =
    $convert.base64Decode(
        'ChlDbGVhclJhbmtpbmdSZWdpb25SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
        'RlbXBvdGVuY3lLZXk=');

@$core.Deprecated('Use clearRankingRegionResponseDescriptor instead')
const ClearRankingRegionResponse$json = {
  '1': 'ClearRankingRegionResponse',
  '2': [
    {
      '1': 'viewer_rank',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.rankings.v1.ViewerRank',
      '10': 'viewerRank'
    },
  ],
};

/// Descriptor for `ClearRankingRegionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearRankingRegionResponseDescriptor =
    $convert.base64Decode(
        'ChpDbGVhclJhbmtpbmdSZWdpb25SZXNwb25zZRJACgt2aWV3ZXJfcmFuaxgBIAEoCzIfLmR6ZX'
        'JvdGgucmFua2luZ3MudjEuVmlld2VyUmFua1IKdmlld2VyUmFuaw==');

@$core.Deprecated('Use recordContentSignalRequestDescriptor instead')
const RecordContentSignalRequest$json = {
  '1': 'RecordContentSignalRequest',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.rankings.v1.ContentSignalKind',
      '10': 'kind'
    },
    {'1': 'idempotency_key', '3': 3, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `RecordContentSignalRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List recordContentSignalRequestDescriptor =
    $convert.base64Decode(
        'ChpSZWNvcmRDb250ZW50U2lnbmFsUmVxdWVzdBIXCgdwb3N0X2lkGAEgASgJUgZwb3N0SWQSOg'
        'oEa2luZBgCIAEoDjImLmR6ZXJvdGgucmFua2luZ3MudjEuQ29udGVudFNpZ25hbEtpbmRSBGtp'
        'bmQSJwoPaWRlbXBvdGVuY3lfa2V5GAMgASgJUg5pZGVtcG90ZW5jeUtleQ==');

@$core.Deprecated('Use recordContentSignalResponseDescriptor instead')
const RecordContentSignalResponse$json = {
  '1': 'RecordContentSignalResponse',
  '2': [
    {'1': 'recorded', '3': 1, '4': 1, '5': 8, '10': 'recorded'},
  ],
};

/// Descriptor for `RecordContentSignalResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List recordContentSignalResponseDescriptor =
    $convert.base64Decode(
        'ChtSZWNvcmRDb250ZW50U2lnbmFsUmVzcG9uc2USGgoIcmVjb3JkZWQYASABKAhSCHJlY29yZG'
        'Vk');

const $core.Map<$core.String, $core.dynamic> RankingServiceBase$json = {
  '1': 'RankingService',
  '2': [
    {
      '1': 'GetLeaderboard',
      '2': '.dzeroth.rankings.v1.GetLeaderboardRequest',
      '3': '.dzeroth.rankings.v1.GetLeaderboardResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetCreatorBreakdown',
      '2': '.dzeroth.rankings.v1.GetCreatorBreakdownRequest',
      '3': '.dzeroth.rankings.v1.GetCreatorBreakdownResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SetRankingRegion',
      '2': '.dzeroth.rankings.v1.SetRankingRegionRequest',
      '3': '.dzeroth.rankings.v1.SetRankingRegionResponse'
    },
    {
      '1': 'ClearRankingRegion',
      '2': '.dzeroth.rankings.v1.ClearRankingRegionRequest',
      '3': '.dzeroth.rankings.v1.ClearRankingRegionResponse'
    },
    {
      '1': 'RecordContentSignal',
      '2': '.dzeroth.rankings.v1.RecordContentSignalRequest',
      '3': '.dzeroth.rankings.v1.RecordContentSignalResponse'
    },
  ],
};

@$core.Deprecated('Use rankingServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    RankingServiceBase$messageJson = {
  '.dzeroth.rankings.v1.GetLeaderboardRequest': GetLeaderboardRequest$json,
  '.dzeroth.rankings.v1.GetLeaderboardResponse': GetLeaderboardResponse$json,
  '.dzeroth.rankings.v1.LeaderboardEntry': LeaderboardEntry$json,
  '.dzeroth.common.v1.AuthorSnapshot': $1.AuthorSnapshot$json,
  '.dzeroth.rankings.v1.ScoreBreakdown': ScoreBreakdown$json,
  '.dzeroth.rankings.v1.ActivePlanPreview': ActivePlanPreview$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.rankings.v1.ViewerRank': ViewerRank$json,
  '.dzeroth.rankings.v1.GetCreatorBreakdownRequest':
      GetCreatorBreakdownRequest$json,
  '.dzeroth.rankings.v1.GetCreatorBreakdownResponse':
      GetCreatorBreakdownResponse$json,
  '.dzeroth.rankings.v1.WeekPlace': WeekPlace$json,
  '.dzeroth.rankings.v1.SetRankingRegionRequest': SetRankingRegionRequest$json,
  '.dzeroth.rankings.v1.SetRankingRegionResponse':
      SetRankingRegionResponse$json,
  '.dzeroth.rankings.v1.ClearRankingRegionRequest':
      ClearRankingRegionRequest$json,
  '.dzeroth.rankings.v1.ClearRankingRegionResponse':
      ClearRankingRegionResponse$json,
  '.dzeroth.rankings.v1.RecordContentSignalRequest':
      RecordContentSignalRequest$json,
  '.dzeroth.rankings.v1.RecordContentSignalResponse':
      RecordContentSignalResponse$json,
};

/// Descriptor for `RankingService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List rankingServiceDescriptor = $convert.base64Decode(
    'Cg5SYW5raW5nU2VydmljZRJuCg5HZXRMZWFkZXJib2FyZBIqLmR6ZXJvdGgucmFua2luZ3Mudj'
    'EuR2V0TGVhZGVyYm9hcmRSZXF1ZXN0GisuZHplcm90aC5yYW5raW5ncy52MS5HZXRMZWFkZXJi'
    'b2FyZFJlc3BvbnNlIgOQAgESfQoTR2V0Q3JlYXRvckJyZWFrZG93bhIvLmR6ZXJvdGgucmFua2'
    'luZ3MudjEuR2V0Q3JlYXRvckJyZWFrZG93blJlcXVlc3QaMC5kemVyb3RoLnJhbmtpbmdzLnYx'
    'LkdldENyZWF0b3JCcmVha2Rvd25SZXNwb25zZSIDkAIBEm8KEFNldFJhbmtpbmdSZWdpb24SLC'
    '5kemVyb3RoLnJhbmtpbmdzLnYxLlNldFJhbmtpbmdSZWdpb25SZXF1ZXN0Gi0uZHplcm90aC5y'
    'YW5raW5ncy52MS5TZXRSYW5raW5nUmVnaW9uUmVzcG9uc2USdQoSQ2xlYXJSYW5raW5nUmVnaW'
    '9uEi4uZHplcm90aC5yYW5raW5ncy52MS5DbGVhclJhbmtpbmdSZWdpb25SZXF1ZXN0Gi8uZHpl'
    'cm90aC5yYW5raW5ncy52MS5DbGVhclJhbmtpbmdSZWdpb25SZXNwb25zZRJ4ChNSZWNvcmRDb2'
    '50ZW50U2lnbmFsEi8uZHplcm90aC5yYW5raW5ncy52MS5SZWNvcmRDb250ZW50U2lnbmFsUmVx'
    'dWVzdBowLmR6ZXJvdGgucmFua2luZ3MudjEuUmVjb3JkQ29udGVudFNpZ25hbFJlc3BvbnNl');
