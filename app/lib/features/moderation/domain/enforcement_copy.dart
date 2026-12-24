import 'package:fixnum/fixnum.dart';

import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// Longest appeal, in code points after trimming (the server allows 1000).
const kMaxAppealCodePoints = 500;

/// What a decision is called on Account status.
String enforcementTitle(EnforcementKind kind) => switch (kind) {
  EnforcementKind.ENFORCEMENT_KIND_WARN => 'Warning',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING => 'Posting restricted',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING => 'Messaging restricted',
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY =>
    'Removed from leaderboards',
  EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY => 'Account suspended',
  EnforcementKind.ENFORCEMENT_KIND_BAN => 'Account banned',
  _ => 'Moderation decision',
};

/// The decision as its subject meets it: what they can't do now, or what
/// happened when it is over (and for a warning, which never restricts).
String enforcementHeadline(pb.Enforcement e) {
  if (e.kind == EnforcementKind.ENFORCEMENT_KIND_WARN) {
    final about = switch (e.targetType) {
      ReportTargetType.REPORT_TARGET_TYPE_POST => 'a post',
      ReportTargetType.REPORT_TARGET_TYPE_MESSAGE => 'a message',
      ReportTargetType.REPORT_TARGET_TYPE_LIST => 'a list',
      ReportTargetType.REPORT_TARGET_TYPE_COMMUNITY => 'a community',
      ReportTargetType.REPORT_TARGET_TYPE_BEACON => 'a plan',
      _ => 'your account',
    };
    return 'Warning about $about';
  }
  return switch ((e.kind, e.active)) {
    (EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING, true) =>
      "You can't post",
    (EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING, false) =>
      'Posting was paused',
    (EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING, true) =>
      "You can't send messages",
    (EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING, false) =>
      'Sending messages was paused',
    (EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY, true) =>
      "You're not on the leaderboards",
    (EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY, false) =>
      'Left out of the leaderboards',
    (EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY, true) =>
      'Your account is suspended',
    (EnforcementKind.ENFORCEMENT_KIND_BAN, true) => 'Your account is banned',
    (
      EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY ||
          EnforcementKind.ENFORCEMENT_KIND_BAN,
      false,
    ) =>
      'Your account was suspended',
    _ => 'Moderation decision',
  };
}

/// Whether [e] closes the whole account, not one feature of it.
bool closesAccount(pb.Enforcement e) =>
    e.active &&
    (e.kind == EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY ||
        e.kind == EnforcementKind.ENFORCEMENT_KIND_BAN);

/// Under a decision that restricts nothing now: how it ended.
String pastEnforcementLine(pb.Enforcement e, String Function(DateTime) day) {
  String on(String what, bool known, DateTime Function() at) =>
      known ? '$what, ${day(at())}' : what;
  final decided = e.hasAppealDecidedAt();
  return switch (e.appealState) {
    AppealState.APPEAL_STATE_PENDING => 'Appeal under review',
    AppealState.APPEAL_STATE_OVERTURNED => on(
      'Your appeal was accepted',
      decided,
      () => e.appealDecidedAt.toDateTime(),
    ),
    AppealState.APPEAL_STATE_UPHELD => on(
      'Appeal reviewed, the decision stands',
      decided,
      () => e.appealDecidedAt.toDateTime(),
    ),
    _ => switch (enforcementEnd(e)) {
      final end? => 'Ended ${day(end)}',
      null when e.hasCreatedAt() => day(e.createdAt.toDateTime()),
      null => 'Ended',
    },
  };
}

/// What the decision does while it is active, in one sentence.
String enforcementEffect(EnforcementKind kind) => switch (kind) {
  EnforcementKind.ENFORCEMENT_KIND_WARN =>
    'A recorded warning. Nothing on your account is restricted.',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING =>
    "You can't post, reply, repost, create lists or communities, or edit "
        'your profile.',
  EnforcementKind.ENFORCEMENT_KIND_RESTRICT_MESSAGING =>
    "You can't send direct or group messages.",
  EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY =>
    "You don't appear on any leaderboard.",
  EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY =>
    "You can't use your account, except to read this page, appeal, or "
        'delete your account.',
  EnforcementKind.ENFORCEMENT_KIND_BAN =>
    'Your account and its posts are hidden until the decision is lifted.',
  _ => '',
};

/// The appeal's state as its subject reads it; null when there is none.
String? appealStateLabel(AppealState state) => switch (state) {
  AppealState.APPEAL_STATE_PENDING => 'Appeal under review',
  AppealState.APPEAL_STATE_UPHELD => 'Appeal reviewed: decision kept',
  AppealState.APPEAL_STATE_OVERTURNED => 'Appeal accepted: decision lifted',
  _ => null,
};

/// Whether the Appeal action is offered: the decision was never appealed.
/// The server is the judge (a lifted one answers a conflict, said in words).
bool canAppeal(pb.Enforcement e) =>
    e.appealState == AppealState.APPEAL_STATE_NONE ||
    e.appealState == AppealState.APPEAL_STATE_UNSPECIFIED;

/// The decision's end, when it has one (WARN and BAN have none).
DateTime? enforcementEnd(pb.Enforcement e) =>
    e.hasExpiresAt() && e.expiresAt.seconds > Int64.ZERO
    ? e.expiresAt.toDateTime()
    : null;

/// Display label of a moderation rule code (`SPAM_LINKS` -> `Spam links`).
String ruleCodeLabel(String code) {
  if (code.isEmpty) return '';
  final words = code.toLowerCase().replaceAll('_', ' ').trim();
  return words[0].toUpperCase() + words.substring(1);
}
