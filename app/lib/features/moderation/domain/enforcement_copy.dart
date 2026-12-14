import 'package:fixnum/fixnum.dart';

import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// Maximum appeal length in code points (after NFC and trim on the server).
const kMaxAppealCodePoints = 1000;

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
