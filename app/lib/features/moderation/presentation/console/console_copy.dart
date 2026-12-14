import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/error_message_mapper.dart';

/// Title of the console page and its Settings row.
const kModerationConsoleTitle = 'Moderation';

/// Queue states a moderator can list, in tab order.
const kCaseStates = <pb.CaseState>[
  pb.CaseState.CASE_STATE_PENDING,
  pb.CaseState.CASE_STATE_IN_REVIEW,
  pb.CaseState.CASE_STATE_ACTIONED,
  pb.CaseState.CASE_STATE_DISMISSED,
];

/// Target types a case can have, in filter order.
const kCaseTargetTypes = <pb.ReportTargetType>[
  pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
  pb.ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT,
  pb.ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
  pb.ReportTargetType.REPORT_TARGET_TYPE_GROUP_MESSAGE,
  pb.ReportTargetType.REPORT_TARGET_TYPE_LIST,
  pb.ReportTargetType.REPORT_TARGET_TYPE_COMMUNITY,
  pb.ReportTargetType.REPORT_TARGET_TYPE_BEACON,
];

/// Severities, most urgent first.
const kCaseSeverities = <pb.CaseSeverity>[
  pb.CaseSeverity.CASE_SEVERITY_URGENT,
  pb.CaseSeverity.CASE_SEVERITY_HIGH,
  pb.CaseSeverity.CASE_SEVERITY_NORMAL,
];

/// What a moderator can enforce from the console (BAN is `opsctl`).
const kConsoleEnforcements = <pb.EnforcementKind>[
  pb.EnforcementKind.ENFORCEMENT_KIND_WARN,
  pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
  pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING,
  pb.EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY,
  pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
];

/// The durations the server accepts for [kind] (none for a warning).
List<int> enforcementDurations(pb.EnforcementKind kind) => switch (kind) {
  pb.EnforcementKind.ENFORCEMENT_KIND_WARN => const [],
  pb.EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY => const [
    1,
    3,
    7,
    30,
    90,
  ],
  _ => const [1, 3, 7, 30],
};

/// The server's rule-code shape: 1-64 of `[A-Z0-9_]`.
final RegExp kRuleCodePattern = RegExp(r'^[A-Z0-9_]{1,64}$');

/// Maximum staff note length in code points.
const kMaxStaffNoteCodePoints = 500;

String caseStateLabel(pb.CaseState s) => switch (s) {
  pb.CaseState.CASE_STATE_PENDING => 'Pending',
  pb.CaseState.CASE_STATE_IN_REVIEW => 'In review',
  pb.CaseState.CASE_STATE_ACTIONED => 'Actioned',
  pb.CaseState.CASE_STATE_DISMISSED => 'Dismissed',
  pb.CaseState.CASE_STATE_APPEALED => 'Appealed',
  pb.CaseState.CASE_STATE_APPEAL_RESOLVED => 'Appeal decided',
  _ => 'Unknown',
};

String severityLabel(pb.CaseSeverity s) => switch (s) {
  pb.CaseSeverity.CASE_SEVERITY_URGENT => 'Urgent',
  pb.CaseSeverity.CASE_SEVERITY_HIGH => 'High',
  pb.CaseSeverity.CASE_SEVERITY_NORMAL => 'Normal',
  _ => 'Unknown',
};

String targetTypeLabel(pb.ReportTargetType t) => switch (t) {
  pb.ReportTargetType.REPORT_TARGET_TYPE_POST => 'Post',
  pb.ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT => 'Account',
  pb.ReportTargetType.REPORT_TARGET_TYPE_MESSAGE => 'Direct message',
  pb.ReportTargetType.REPORT_TARGET_TYPE_GROUP_MESSAGE => 'Group message',
  pb.ReportTargetType.REPORT_TARGET_TYPE_LIST => 'List',
  pb.ReportTargetType.REPORT_TARGET_TYPE_COMMUNITY => 'Community',
  pb.ReportTargetType.REPORT_TARGET_TYPE_BEACON => 'Plan',
  _ => 'Unknown',
};

/// Short reason name for staff (the reporter-facing sentence is longer).
String reasonShortLabel(pb.ReportReason r) {
  final name = r.name.replaceFirst('REPORT_REASON_', '').toLowerCase();
  final words = name.replaceAll('_', ' ');
  return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
}

String reporterAgeLabel(pb.ReporterAge a) => switch (a) {
  pb.ReporterAge.REPORTER_AGE_UNDER_1_DAY => 'Account under 1 day old',
  pb.ReporterAge.REPORTER_AGE_UNDER_1_WEEK => 'Account under 1 week old',
  pb.ReporterAge.REPORTER_AGE_OLDER => 'Established account',
  _ => 'Account age unknown',
};

String staffRoleLabel(pb.StaffRole r) => switch (r) {
  pb.StaffRole.STAFF_ROLE_ADMIN => 'Admin',
  pb.StaffRole.STAFF_ROLE_PLATFORM_MODERATOR => 'Moderator',
  _ => 'System',
};

/// Moderator-facing meaning of a link signal the server computed.
String linkFlagLabel(String flag) => switch (flag) {
  'SHORTENER' => 'Link shortener',
  'IP_HOST' => 'Raw IP address',
  'PUNYCODE' => 'Punycode host',
  'USERINFO' => 'User info in link',
  'LOOKALIKE' => 'Brand look-alike',
  'RISKY_TLD' => 'High-risk domain',
  'CREDENTIAL_BAIT' => 'Credential bait',
  'MANY_LINKS' => 'Many links',
  _ => flag,
};

/// Error copy inside the console. A conflict names what changed; the case
/// has already been reloaded when it shows.
String consoleErrorMessage(AppException error) => switch (error) {
  ModerationConflictException(conflict: ModerationConflict.changed) =>
    'This case changed while you were looking. It has been reloaded; check '
        'it and try again.',
  ModerationConflictException(conflict: ModerationConflict.claimed) =>
    'Another moderator is reviewing this case.',
  ModerationConflictException(conflict: ModerationConflict.state) =>
    "This can't be done in the case's current state. It has been reloaded.",
  ModerationConflictException() =>
    'This case changed. It has been reloaded; try again.',
  ValidationException(field: 'rule_code') =>
    'Use a rule code of capital letters, digits and underscores.',
  ValidationException(field: 'action') =>
    'That action is not available for this kind of case.',
  ValidationException(field: 'kind') ||
  ValidationException(
    field: 'duration_days',
  ) => 'Pick a valid enforcement and duration.',
  ValidationException() => 'Check the fields and try again.',
  NotFoundException() => 'This case or appeal no longer exists.',
  // The server's FORBIDDEN (shared with communities): the staff role is gone,
  // or the issuing moderator tried to decide their own decision's appeal.
  CommunityForbiddenException() =>
    "You can't do that. Your staff role may have changed, or you issued this "
        'decision yourself.',
  _ => commonActionErrorMessage(
    error,
    fallback: "Couldn't complete that. Please try again.",
  ),
};
