import 'package:flutter/foundation.dart';

import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// One way to settle a case: whether the content goes, and what happens to
/// the account behind it.
@immutable
class CaseDecision {
  const CaseDecision({this.remove = false, this.kind, this.days = 0});

  /// No rule was broken: nothing is removed and nobody is acted on.
  static const none = CaseDecision();

  /// Take the content down.
  final bool remove;

  /// What the account gets; null for nothing.
  final EnforcementKind? kind;

  /// How long [kind] lasts; 0 for a warning.
  final int days;

  bool get breaksNoRule => !remove && kind == null;

  /// The person is told: the message written to them has a reader.
  bool get reachesAuthor => kind != null;

  /// How the server closes the case.
  CaseAction get action => remove
      ? CaseAction.CASE_ACTION_TAKEDOWN_CONTENT
      : kind != null
      ? CaseAction.CASE_ACTION_ACCOUNT_ENFORCED
      : CaseAction.CASE_ACTION_DISMISS;

  @override
  bool operator ==(Object other) =>
      other is CaseDecision &&
      other.remove == remove &&
      other.kind == kind &&
      other.days == days;

  @override
  int get hashCode => Object.hash(remove, kind, days);
}

/// The decisions offered first for a case about [target], strictest last but
/// for "No rule broken". Only a post can be taken down here (the server
/// supports no other content yet).
List<(CaseDecision, String)> usualDecisions(ReportTargetType target) {
  final message =
      target == ReportTargetType.REPORT_TARGET_TYPE_MESSAGE ||
      target == ReportTargetType.REPORT_TARGET_TYPE_GROUP_MESSAGE;
  if (target == ReportTargetType.REPORT_TARGET_TYPE_POST) {
    return const [
      (CaseDecision(remove: true), 'Remove the post'),
      (
        CaseDecision(remove: true, kind: EnforcementKind.ENFORCEMENT_KIND_WARN),
        'Remove and warn',
      ),
      (
        CaseDecision(
          remove: true,
          kind: EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
          days: 7,
        ),
        'Remove and pause posting, 7 days',
      ),
      (CaseDecision.none, 'No rule broken'),
    ];
  }
  return [
    const (
      CaseDecision(kind: EnforcementKind.ENFORCEMENT_KIND_WARN),
      'Warn the person',
    ),
    message
        ? const (
            CaseDecision(
              kind: EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING,
              days: 7,
            ),
            'Pause messages, 7 days',
          )
        : const (
            CaseDecision(
              kind: EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
              days: 7,
            ),
            'Pause posting, 7 days',
          ),
    const (CaseDecision.none, 'No rule broken'),
  ];
}

/// Everything a moderator can do to an account from here (a ban is an
/// operator's).
const kAccountMeasures = <EnforcementKind>[
  EnforcementKind.ENFORCEMENT_KIND_WARN,
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING,
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY,
  EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
];

/// The lengths the server accepts for [kind], in days (none for a warning).
List<int> measureDays(EnforcementKind kind) => switch (kind) {
  EnforcementKind.ENFORCEMENT_KIND_WARN => const [],
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY => const [
    1,
    3,
    7,
    30,
    90,
  ],
  _ => const [1, 3, 7, 30],
};

/// What [kind] does to the person, as a moderator reads it.
String measureEffect(EnforcementKind kind) => switch (kind) {
  EnforcementKind.ENFORCEMENT_KIND_WARN =>
    'Recorded and shown to them. Nothing is restricted.',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING =>
    "They can't post, reply, repost, create anything or edit their profile.",
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING =>
    "They can't send direct or group messages.",
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY =>
    "They don't appear on any leaderboard.",
  EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY =>
    "They can't use the account, except to read the decision, appeal or "
        'delete the account.',
  _ => '',
};

/// [kind] as a step a moderator takes.
String measureLabel(EnforcementKind kind) => switch (kind) {
  EnforcementKind.ENFORCEMENT_KIND_WARN => 'Warn',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING => 'Pause posting',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING => 'Pause messages',
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY =>
    'Take off the leaderboards',
  EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY => 'Suspend the account',
  _ => '',
};
