import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/format/error_message_mapper.dart';
import '../../../../shared/format/relative_time.dart';
import '../../domain/report_rules.dart';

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

/// Maximum staff note length in code points.
const kMaxStaffNoteCodePoints = 500;

String caseStateLabel(pb.CaseState s) => switch (s) {
  pb.CaseState.CASE_STATE_PENDING => 'Open',
  pb.CaseState.CASE_STATE_IN_REVIEW => 'In review',
  pb.CaseState.CASE_STATE_ACTIONED => 'Acted on',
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

/// What a case is about, in a word or two: the danger the server saw in its
/// link, else the reason most people gave.
String caseTitle(pb.ModerationCase c) {
  for (final flag in const ['CREDENTIAL_BAIT', 'LOOKALIKE']) {
    if (c.linkFlags.contains(flag)) return linkFlagLabel(flag);
  }
  final top = caseReasons(c).firstOrNull;
  return top == null ? 'Report' : reportReasonLabel(top.reason);
}

/// The reasons of [c], most given first.
List<pb.ReasonCount> caseReasons(pb.ModerationCase c) =>
    [...c.reasons]..sort((a, b) => b.count.compareTo(a.count));

/// "2h old", and past a week the day it came in.
String caseAge(pb.ModerationCase c, DateTime now) {
  if (!c.hasFirstReportedAt()) return '';
  final at = c.firstReportedAt.toDateTime();
  final age = formatRelativeTime(at, now);
  if (age == 'now') return 'new';
  return now.difference(at).inDays < 7 ? '$age old' : 'since $age';
}

/// "6 reports" (one per person).
String caseReports(pb.ModerationCase c) =>
    '${c.reporterCount} report${c.reporterCount == 1 ? '' : 's'}';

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
  ValidationException(field: 'action') =>
    'That action is not available for this kind of case.',
  ValidationException(field: 'kind') ||
  ValidationException(
    field: 'duration_days',
  ) => 'Pick a valid enforcement and duration.',
  ValidationException() => 'Check the fields and try again.',
  ReauthRequiredException() => "Not applied. Confirm it's you to decide.",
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
