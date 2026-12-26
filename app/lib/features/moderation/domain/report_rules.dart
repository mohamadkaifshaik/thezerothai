import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// Longest optional note, in code points (<= 500).
const kMaxReportNoteCodePoints = 500;

/// The reasons asked first, in display order. [ReportReason.REPORT_REASON_OTHER]
/// ("Something else") brings up [kOtherReportReasons].
const kReportReasons = <ReportReason>[
  ReportReason.REPORT_REASON_HARASSMENT,
  ReportReason.REPORT_REASON_HATE,
  ReportReason.REPORT_REASON_SPAM,
  ReportReason.REPORT_REASON_VIOLENCE,
  ReportReason.REPORT_REASON_PRIVACY,
  ReportReason.REPORT_REASON_OTHER,
];

/// The reasons under "Something else". Each has its own place in the review
/// queue, so it stays a reason of its own; none has to be chosen.
const kOtherReportReasons = <ReportReason>[
  ReportReason.REPORT_REASON_CHILD_SAFETY,
  ReportReason.REPORT_REASON_CREDIBLE_THREAT,
  ReportReason.REPORT_REASON_SELF_HARM,
  ReportReason.REPORT_REASON_SEXUAL,
  ReportReason.REPORT_REASON_SCAM,
  ReportReason.REPORT_REASON_IMPERSONATION,
  ReportReason.REPORT_REASON_ILLEGAL,
];

/// Short user-facing label of [reason].
String reportReasonLabel(ReportReason reason) => switch (reason) {
  ReportReason.REPORT_REASON_HARASSMENT => 'Harassment',
  ReportReason.REPORT_REASON_HATE => 'Hate',
  ReportReason.REPORT_REASON_SPAM => 'Spam',
  ReportReason.REPORT_REASON_VIOLENCE => 'Violence or threats',
  ReportReason.REPORT_REASON_PRIVACY => 'Private information',
  ReportReason.REPORT_REASON_CHILD_SAFETY => 'Harm to a child',
  ReportReason.REPORT_REASON_CREDIBLE_THREAT =>
    'A threat to a specific person or place',
  ReportReason.REPORT_REASON_SELF_HARM => 'Self-harm',
  ReportReason.REPORT_REASON_SEXUAL => 'Sexual or explicit',
  ReportReason.REPORT_REASON_SCAM => 'A scam or phishing',
  ReportReason.REPORT_REASON_IMPERSONATION => 'Pretending to be someone',
  ReportReason.REPORT_REASON_ILLEGAL => 'Something illegal',
  _ => 'Something else',
};

/// Code points in [note] (what the server counts).
int reportNoteLength(String note) => note.runes.length;

/// Shown under "Something else" when reporting a post: there is no
/// separate reason for a poll that asks for sensitive personal information
/// (health, religion, politics, sex life, ethnicity, union, genetic or
/// biometric data); "Something else" with this note is how it is reported.
const kReportOtherPostNote =
    'Use this for a poll that asks people for sensitive personal '
    'information, such as health, religion or beliefs, or political opinions.';
