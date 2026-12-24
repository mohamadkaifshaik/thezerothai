import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// The rules a decision can cite: the code the server keeps, and the rule as
/// the community rules page names it, short.
const kCommunityRules = <String, String>{
  'HARASSMENT': 'Harassment',
  'THREATS': 'Threats',
  'DISCRIMINATION': 'Hate and discrimination',
  'CHILD_SAFETY': 'Child safety',
  'INTIMATE_CONTENT': 'Intimate content without consent',
  'PRIVACY': 'Private information',
  'FRAUD': 'Scams and fraud',
  'SPAM': 'Spam',
  'MALWARE': 'Malware',
  'FAKE_ENGAGEMENT': 'Fake engagement',
  'RIGHTS': "Others' rights",
  'SENSITIVE_POLLS': 'Sensitive questions in polls',
};

/// The code of a case closed because no rule was broken.
const kNoRuleBroken = 'NONE';

/// Display label of a rule code: the rule's name, else the code in words
/// (`SPAM_LINKS`, one an operator typed, reads `Spam links`).
String ruleCodeLabel(String code) {
  if (code.isEmpty) return '';
  if (kCommunityRules[code] case final name?) return name;
  final words = code.toLowerCase().replaceAll('_', ' ').trim();
  return words[0].toUpperCase() + words.substring(1);
}

/// The rule most reports of [reason] are about, to start from.
String ruleFor(ReportReason reason) => switch (reason) {
  ReportReason.REPORT_REASON_SPAM => 'SPAM',
  ReportReason.REPORT_REASON_SCAM ||
  ReportReason.REPORT_REASON_IMPERSONATION => 'FRAUD',
  ReportReason.REPORT_REASON_HATE => 'DISCRIMINATION',
  ReportReason.REPORT_REASON_VIOLENCE ||
  ReportReason.REPORT_REASON_CREDIBLE_THREAT => 'THREATS',
  ReportReason.REPORT_REASON_CHILD_SAFETY => 'CHILD_SAFETY',
  ReportReason.REPORT_REASON_SEXUAL => 'INTIMATE_CONTENT',
  ReportReason.REPORT_REASON_PRIVACY => 'PRIVACY',
  _ => 'HARASSMENT',
};
