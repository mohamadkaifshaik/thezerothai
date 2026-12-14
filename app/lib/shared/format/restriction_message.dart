import '../../core/network/app_exception.dart';
import 'scheduled_time.dart';

/// Where the app explains a moderation decision and takes its appeal.
const kAccountStatusHint = 'See Settings > Account status for details.';

/// The sentence for a moderation [restriction] that refused an action, with
/// its end ([until], shown in the device zone) when known. Names what is
/// restricted and where to read and appeal the decision; never the reporter
/// or the moderator (the server does not send them).
String restrictionMessage(AccountRestriction restriction, DateTime? until) {
  final end = until == null ? '' : ' until ${formatScheduledTime(until)}';
  final what = switch (restriction) {
    AccountRestriction.account => 'Your account is suspended$end.',
    AccountRestriction.posting => "You can't post$end.",
    AccountRestriction.messaging => "You can't send messages$end.",
  };
  return '$what $kAccountStatusHint';
}
