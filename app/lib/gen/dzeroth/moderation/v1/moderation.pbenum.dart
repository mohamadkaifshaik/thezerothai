// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/moderation.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class ReportTargetType extends $pb.ProtobufEnum {
  static const ReportTargetType REPORT_TARGET_TYPE_UNSPECIFIED =
      ReportTargetType._(
          0, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_UNSPECIFIED');
  static const ReportTargetType REPORT_TARGET_TYPE_POST =
      ReportTargetType._(1, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_POST');
  static const ReportTargetType REPORT_TARGET_TYPE_ACCOUNT =
      ReportTargetType._(2, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_ACCOUNT');

  /// A direct message. target_id = "<convId>:<msgId>": the conversation id and the message id, 32
  /// lower-case hex each, joined by ":". Only a participant may report, and only the peer's message (own => VALIDATION
  /// "target_id"). The evidence is that one message's text, the sender's handle and its time; nothing else from the
  /// conversation. Needs FEATURE_MESSAGING not globally off; the existing reports quota applies. For a message of an
  /// end-to-end encrypted conversation the server holds no text: the reporter sends the decrypted content in
  /// ReportContentRequest.message_payload, which the server checks against the sender's commitment.
  static const ReportTargetType REPORT_TARGET_TYPE_MESSAGE =
      ReportTargetType._(3, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_MESSAGE');

  /// A list. target_id = the list id (19 digits). Only a list the caller may see can be
  /// reported; a private, hidden, missing or blocking-owner list is the one NOT_FOUND "list not found", and the caller's own
  /// list => VALIDATION "target_id". The evidence is the owner's handle, the list's name and description and its creation
  /// time (no member id), kept in the report document with the post evidence's retention. Needs FEATURE_LISTS not globally
  /// off; the existing reports quota applies.
  static const ReportTargetType REPORT_TARGET_TYPE_LIST =
      ReportTargetType._(4, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_LIST');

  /// A community. target_id = the community id (19 digits, else VALIDATION "target_id"). A missing or
  /// SUSPENDED community is the one NOT_FOUND "community not found"; an ARCHIVED one is reportable; the caller's own
  /// community (the caller is its owner) => VALIDATION "target_id". A block with the owner does not refuse it (the
  /// community is public). The evidence is the owner's handle (empty for an ownerless ARCHIVED community), the
  /// community's name, description and rules and its creation time (no member id, no child doc), kept in the report
  /// document with the post evidence's retention. Reports of posts in a community use REPORT_TARGET_TYPE_POST; they go to
  /// the platform only, never to the community's moderators. Needs FEATURE_COMMUNITIES not globally off (else
  /// FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "communities", before any lookup); the existing reports quota
  /// applies.
  static const ReportTargetType REPORT_TARGET_TYPE_COMMUNITY =
      ReportTargetType._(
          5, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_COMMUNITY');

  /// A beacon (plan). target_id = the beacon id (19 digits, else VALIDATION "target_id"). Who may see the beacon may
  /// report it: a missing or hidden beacon, one whose organiser is gone, one in a community the caller is not a JOINED
  /// member of, and one whose organiser has a block with the caller are all the one NOT_FOUND "beacon not found" (a
  /// CANCELLED or ENDED beacon is still reportable); the caller's own beacon (the caller is its organiser) => VALIDATION "target_id". The
  /// evidence is the organiser's handle, the beacon's title, details and venue and its creation time (no participant id,
  /// no child doc), kept in the report document with the post evidence's retention. Needs FEATURE_BEACONS not globally off
  /// (else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "beacons", before any lookup); the existing
  /// reports quota applies. Takedown is `opsctl beacon hide` (resolves the report TAKEDOWN).
  static const ReportTargetType REPORT_TARGET_TYPE_BEACON =
      ReportTargetType._(6, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_BEACON');

  /// A group chat message. target_id = "<groupId>:<msgId>": the group id and the message id, 32 lower-case hex each,
  /// joined by ":" (else VALIDATION "target_id"). Only a current member who could see the message (sent after they
  /// joined) may report it, and only someone else's text message that is not unsent; every other case is the one
  /// NOT_FOUND "message not found"; the caller's own message is VALIDATION "target_id". Needs FEATURE_GROUPS not globally
  /// off (FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "groups"). Evidence: that one message's text, the
  /// sender's handle and its time, nothing else of the group. An encrypted group's message needs message_payload exactly
  /// as a direct message does (the same commitment check against the group message's report_commitment).
  static const ReportTargetType REPORT_TARGET_TYPE_GROUP_MESSAGE =
      ReportTargetType._(
          7, _omitEnumNames ? '' : 'REPORT_TARGET_TYPE_GROUP_MESSAGE');

  static const $core.List<ReportTargetType> values = <ReportTargetType>[
    REPORT_TARGET_TYPE_UNSPECIFIED,
    REPORT_TARGET_TYPE_POST,
    REPORT_TARGET_TYPE_ACCOUNT,
    REPORT_TARGET_TYPE_MESSAGE,
    REPORT_TARGET_TYPE_LIST,
    REPORT_TARGET_TYPE_COMMUNITY,
    REPORT_TARGET_TYPE_BEACON,
    REPORT_TARGET_TYPE_GROUP_MESSAGE,
  ];

  static final $core.List<ReportTargetType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static ReportTargetType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReportTargetType._(super.value, super.name);
}

/// Reasons shown in the client sheet. Values are never renumbered or reused (buf breaking).
class ReportReason extends $pb.ProtobufEnum {
  static const ReportReason REPORT_REASON_UNSPECIFIED =
      ReportReason._(0, _omitEnumNames ? '' : 'REPORT_REASON_UNSPECIFIED');
  static const ReportReason REPORT_REASON_SPAM =
      ReportReason._(1, _omitEnumNames ? '' : 'REPORT_REASON_SPAM');
  static const ReportReason REPORT_REASON_HARASSMENT =
      ReportReason._(2, _omitEnumNames ? '' : 'REPORT_REASON_HARASSMENT');
  static const ReportReason REPORT_REASON_HATE =
      ReportReason._(3, _omitEnumNames ? '' : 'REPORT_REASON_HATE');
  static const ReportReason REPORT_REASON_VIOLENCE =
      ReportReason._(4, _omitEnumNames ? '' : 'REPORT_REASON_VIOLENCE');
  static const ReportReason REPORT_REASON_SEXUAL =
      ReportReason._(5, _omitEnumNames ? '' : 'REPORT_REASON_SEXUAL');
  static const ReportReason REPORT_REASON_SELF_HARM =
      ReportReason._(6, _omitEnumNames ? '' : 'REPORT_REASON_SELF_HARM');
  static const ReportReason REPORT_REASON_ILLEGAL =
      ReportReason._(7, _omitEnumNames ? '' : 'REPORT_REASON_ILLEGAL');
  static const ReportReason REPORT_REASON_IMPERSONATION =
      ReportReason._(8, _omitEnumNames ? '' : 'REPORT_REASON_IMPERSONATION');
  static const ReportReason REPORT_REASON_OTHER =
      ReportReason._(9, _omitEnumNames ? '' : 'REPORT_REASON_OTHER');

  /// Sexual exploitation or endangerment of a minor. Always URGENT and places the case under a preservation hold: the
  /// case, its reports and their evidence are kept (no retention expiry) until an ADMIN releases the hold.
  static const ReportReason REPORT_REASON_CHILD_SAFETY =
      ReportReason._(10, _omitEnumNames ? '' : 'REPORT_REASON_CHILD_SAFETY');

  /// Fraud, phishing, a fake giveaway. With risky links in the snapshot the case is at least HIGH.
  static const ReportReason REPORT_REASON_SCAM =
      ReportReason._(11, _omitEnumNames ? '' : 'REPORT_REASON_SCAM');

  /// A specific threat against a person or place. URGENT from an established reporter, like VIOLENCE.
  static const ReportReason REPORT_REASON_CREDIBLE_THREAT =
      ReportReason._(12, _omitEnumNames ? '' : 'REPORT_REASON_CREDIBLE_THREAT');

  /// Someone's private information (address, documents, intimate images) shared without consent.
  static const ReportReason REPORT_REASON_PRIVACY =
      ReportReason._(13, _omitEnumNames ? '' : 'REPORT_REASON_PRIVACY');

  static const $core.List<ReportReason> values = <ReportReason>[
    REPORT_REASON_UNSPECIFIED,
    REPORT_REASON_SPAM,
    REPORT_REASON_HARASSMENT,
    REPORT_REASON_HATE,
    REPORT_REASON_VIOLENCE,
    REPORT_REASON_SEXUAL,
    REPORT_REASON_SELF_HARM,
    REPORT_REASON_ILLEGAL,
    REPORT_REASON_IMPERSONATION,
    REPORT_REASON_OTHER,
    REPORT_REASON_CHILD_SAFETY,
    REPORT_REASON_SCAM,
    REPORT_REASON_CREDIBLE_THREAT,
    REPORT_REASON_PRIVACY,
  ];

  static final $core.List<ReportReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 13);
  static ReportReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReportReason._(super.value, super.name);
}

class StaffRole extends $pb.ProtobufEnum {
  static const StaffRole STAFF_ROLE_UNSPECIFIED =
      StaffRole._(0, _omitEnumNames ? '' : 'STAFF_ROLE_UNSPECIFIED');
  static const StaffRole STAFF_ROLE_NONE =
      StaffRole._(1, _omitEnumNames ? '' : 'STAFF_ROLE_NONE');
  static const StaffRole STAFF_ROLE_PLATFORM_MODERATOR =
      StaffRole._(2, _omitEnumNames ? '' : 'STAFF_ROLE_PLATFORM_MODERATOR');
  static const StaffRole STAFF_ROLE_ADMIN =
      StaffRole._(3, _omitEnumNames ? '' : 'STAFF_ROLE_ADMIN');

  static const $core.List<StaffRole> values = <StaffRole>[
    STAFF_ROLE_UNSPECIFIED,
    STAFF_ROLE_NONE,
    STAFF_ROLE_PLATFORM_MODERATOR,
    STAFF_ROLE_ADMIN,
  ];

  static final $core.List<StaffRole?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static StaffRole? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StaffRole._(super.value, super.name);
}

class CaseState extends $pb.ProtobufEnum {
  static const CaseState CASE_STATE_UNSPECIFIED =
      CaseState._(0, _omitEnumNames ? '' : 'CASE_STATE_UNSPECIFIED');
  static const CaseState CASE_STATE_PENDING =
      CaseState._(1, _omitEnumNames ? '' : 'CASE_STATE_PENDING');
  static const CaseState CASE_STATE_IN_REVIEW =
      CaseState._(2, _omitEnumNames ? '' : 'CASE_STATE_IN_REVIEW');
  static const CaseState CASE_STATE_ACTIONED =
      CaseState._(3, _omitEnumNames ? '' : 'CASE_STATE_ACTIONED');
  static const CaseState CASE_STATE_DISMISSED =
      CaseState._(4, _omitEnumNames ? '' : 'CASE_STATE_DISMISSED');
  static const CaseState CASE_STATE_APPEALED =
      CaseState._(5, _omitEnumNames ? '' : 'CASE_STATE_APPEALED');
  static const CaseState CASE_STATE_APPEAL_RESOLVED =
      CaseState._(6, _omitEnumNames ? '' : 'CASE_STATE_APPEAL_RESOLVED');

  static const $core.List<CaseState> values = <CaseState>[
    CASE_STATE_UNSPECIFIED,
    CASE_STATE_PENDING,
    CASE_STATE_IN_REVIEW,
    CASE_STATE_ACTIONED,
    CASE_STATE_DISMISSED,
    CASE_STATE_APPEALED,
    CASE_STATE_APPEAL_RESOLVED,
  ];

  static final $core.List<CaseState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static CaseState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CaseState._(super.value, super.name);
}

/// How soon a case needs a moderator. URGENT needs an urgent reason (self-harm, illegal, violence, credible threat) from at
/// least one established reporter (account at least a week old), so a fresh account cannot page the on-call, or a
/// CHILD_SAFETY report from anyone; HIGH is an urgent reason from newer accounts only, 5 or more weighted reporters, or a
/// spam or scam report whose links score as high risk; NORMAL is the rest.
class CaseSeverity extends $pb.ProtobufEnum {
  static const CaseSeverity CASE_SEVERITY_UNSPECIFIED =
      CaseSeverity._(0, _omitEnumNames ? '' : 'CASE_SEVERITY_UNSPECIFIED');
  static const CaseSeverity CASE_SEVERITY_NORMAL =
      CaseSeverity._(1, _omitEnumNames ? '' : 'CASE_SEVERITY_NORMAL');
  static const CaseSeverity CASE_SEVERITY_HIGH =
      CaseSeverity._(2, _omitEnumNames ? '' : 'CASE_SEVERITY_HIGH');
  static const CaseSeverity CASE_SEVERITY_URGENT =
      CaseSeverity._(3, _omitEnumNames ? '' : 'CASE_SEVERITY_URGENT');

  static const $core.List<CaseSeverity> values = <CaseSeverity>[
    CASE_SEVERITY_UNSPECIFIED,
    CASE_SEVERITY_NORMAL,
    CASE_SEVERITY_HIGH,
    CASE_SEVERITY_URGENT,
  ];

  static final $core.List<CaseSeverity?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static CaseSeverity? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CaseSeverity._(super.value, super.name);
}

class CaseAction extends $pb.ProtobufEnum {
  static const CaseAction CASE_ACTION_UNSPECIFIED =
      CaseAction._(0, _omitEnumNames ? '' : 'CASE_ACTION_UNSPECIFIED');

  /// No violation: every open report is resolved DISMISSED.
  static const CaseAction CASE_ACTION_DISMISS =
      CaseAction._(1, _omitEnumNames ? '' : 'CASE_ACTION_DISMISS');

  /// Take the content down (POST only for now): reports resolved TAKEDOWN.
  static const CaseAction CASE_ACTION_TAKEDOWN_CONTENT =
      CaseAction._(2, _omitEnumNames ? '' : 'CASE_ACTION_TAKEDOWN_CONTENT');

  /// The account was acted on instead: every open report is resolved ENFORCED. Refused (MODERATION_CONFLICT, state) while
  /// no enforcement was issued under this case, or every one was lifted.
  static const CaseAction CASE_ACTION_ACCOUNT_ENFORCED =
      CaseAction._(3, _omitEnumNames ? '' : 'CASE_ACTION_ACCOUNT_ENFORCED');

  static const $core.List<CaseAction> values = <CaseAction>[
    CASE_ACTION_UNSPECIFIED,
    CASE_ACTION_DISMISS,
    CASE_ACTION_TAKEDOWN_CONTENT,
    CASE_ACTION_ACCOUNT_ENFORCED,
  ];

  static final $core.List<CaseAction?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static CaseAction? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CaseAction._(super.value, super.name);
}

/// The reporter's account age when reporting, so a moderator can weigh a burst of new accounts without seeing who they are.
class ReporterAge extends $pb.ProtobufEnum {
  static const ReporterAge REPORTER_AGE_UNSPECIFIED =
      ReporterAge._(0, _omitEnumNames ? '' : 'REPORTER_AGE_UNSPECIFIED');
  static const ReporterAge REPORTER_AGE_UNDER_1_DAY =
      ReporterAge._(1, _omitEnumNames ? '' : 'REPORTER_AGE_UNDER_1_DAY');
  static const ReporterAge REPORTER_AGE_UNDER_1_WEEK =
      ReporterAge._(2, _omitEnumNames ? '' : 'REPORTER_AGE_UNDER_1_WEEK');
  static const ReporterAge REPORTER_AGE_OLDER =
      ReporterAge._(3, _omitEnumNames ? '' : 'REPORTER_AGE_OLDER');

  static const $core.List<ReporterAge> values = <ReporterAge>[
    REPORTER_AGE_UNSPECIFIED,
    REPORTER_AGE_UNDER_1_DAY,
    REPORTER_AGE_UNDER_1_WEEK,
    REPORTER_AGE_OLDER,
  ];

  static final $core.List<ReporterAge?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ReporterAge? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ReporterAge._(super.value, super.name);
}

/// What an enforcement does. Restrictions are checked server-side on every call (60 s cache per instance).
class EnforcementKind extends $pb.ProtobufEnum {
  static const EnforcementKind ENFORCEMENT_KIND_UNSPECIFIED = EnforcementKind._(
      0, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_UNSPECIFIED');

  /// A recorded warning: no restriction.
  static const EnforcementKind ENFORCEMENT_KIND_WARN =
      EnforcementKind._(1, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_WARN');

  /// No new posts, replies, reposts, articles, plans, lists, communities, story nodes or profile edits until expires_at.
  static const EnforcementKind ENFORCEMENT_KIND_RESTRICT_POSTING =
      EnforcementKind._(
          2, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_RESTRICT_POSTING');

  /// No new direct or group messages (MLS control messages still pass) until expires_at.
  static const EnforcementKind ENFORCEMENT_KIND_RESTRICT_MESSAGING =
      EnforcementKind._(
          3, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_RESTRICT_MESSAGING');

  /// Left out of every leaderboard rollup until expires_at.
  static const EnforcementKind ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY =
      EnforcementKind._(
          4, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY');

  /// Every RPC but GetMyEnforcements, SubmitAppeal, DeleteAccount and the export of the own data (RequestAccountExport,
  /// GetAccountExport) is ACCOUNT_RESTRICTED until expires_at.
  static const EnforcementKind ENFORCEMENT_KIND_SUSPEND_TEMPORARY =
      EnforcementKind._(
          5, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_SUSPEND_TEMPORARY');

  /// The account is suspended with `opsctl suspend-user` (its posts hidden) until an operator lifts it. No expires_at.
  static const EnforcementKind ENFORCEMENT_KIND_BAN =
      EnforcementKind._(6, _omitEnumNames ? '' : 'ENFORCEMENT_KIND_BAN');

  static const $core.List<EnforcementKind> values = <EnforcementKind>[
    ENFORCEMENT_KIND_UNSPECIFIED,
    ENFORCEMENT_KIND_WARN,
    ENFORCEMENT_KIND_RESTRICT_POSTING,
    ENFORCEMENT_KIND_RESTRICT_MESSAGING,
    ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY,
    ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
    ENFORCEMENT_KIND_BAN,
  ];

  static final $core.List<EnforcementKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static EnforcementKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EnforcementKind._(super.value, super.name);
}

class AppealState extends $pb.ProtobufEnum {
  static const AppealState APPEAL_STATE_UNSPECIFIED =
      AppealState._(0, _omitEnumNames ? '' : 'APPEAL_STATE_UNSPECIFIED');
  static const AppealState APPEAL_STATE_NONE =
      AppealState._(1, _omitEnumNames ? '' : 'APPEAL_STATE_NONE');
  static const AppealState APPEAL_STATE_PENDING =
      AppealState._(2, _omitEnumNames ? '' : 'APPEAL_STATE_PENDING');
  static const AppealState APPEAL_STATE_UPHELD =
      AppealState._(3, _omitEnumNames ? '' : 'APPEAL_STATE_UPHELD');
  static const AppealState APPEAL_STATE_OVERTURNED =
      AppealState._(4, _omitEnumNames ? '' : 'APPEAL_STATE_OVERTURNED');

  static const $core.List<AppealState> values = <AppealState>[
    APPEAL_STATE_UNSPECIFIED,
    APPEAL_STATE_NONE,
    APPEAL_STATE_PENDING,
    APPEAL_STATE_UPHELD,
    APPEAL_STATE_OVERTURNED,
  ];

  static final $core.List<AppealState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static AppealState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AppealState._(super.value, super.name);
}

class AppealDecision extends $pb.ProtobufEnum {
  static const AppealDecision APPEAL_DECISION_UNSPECIFIED =
      AppealDecision._(0, _omitEnumNames ? '' : 'APPEAL_DECISION_UNSPECIFIED');
  static const AppealDecision APPEAL_DECISION_UPHOLD =
      AppealDecision._(1, _omitEnumNames ? '' : 'APPEAL_DECISION_UPHOLD');
  static const AppealDecision APPEAL_DECISION_OVERTURN =
      AppealDecision._(2, _omitEnumNames ? '' : 'APPEAL_DECISION_OVERTURN');

  static const $core.List<AppealDecision> values = <AppealDecision>[
    APPEAL_DECISION_UNSPECIFIED,
    APPEAL_DECISION_UPHOLD,
    APPEAL_DECISION_OVERTURN,
  ];

  static final $core.List<AppealDecision?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static AppealDecision? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AppealDecision._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
