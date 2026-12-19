//
//  Generated code. Do not modify.
//  source: dzeroth/moderation/v1/moderation.proto
//

import "package:connectrpc/connect.dart" as connect;
import "moderation.pb.dart" as dzerothmoderationv1moderation;

abstract final class ModerationService {
  /// Fully-qualified name of the ModerationService service.
  static const name = 'dzeroth.moderation.v1.ModerationService';

  /// Report a post or an account. Quota: 20 reports/day (quotas/{uid}, `reports` counter; 5/day for accounts younger
  /// than 24 h).
  /// target_type POST: target_id is a 19-digit post id; the post must be visible to the caller exactly as GetPost
  /// defines (missing, deleted, taken-down, blocked-author or non-ACTIVE-author => NOT_FOUND, one message for every
  /// cause). target_type ACCOUNT: target_id is a user id; visible exactly as GetProfile defines (missing, non-ACTIVE
  /// or blocked-the-caller => NOT_FOUND).
  /// Reporting your own post, account, message, list or community (one you own) => INVALID_ARGUMENT + VALIDATION field
  /// "target_id".
  /// note: optional, <= 500 code points after NFC and trim; control characters other than LF => VALIDATION "note".
  /// The report doc copies the reported post's text, author handle and media ids ("evidence"), so a later author
  /// delete does not destroy it. For target_type ACCOUNT the evidence is the profile as the reporter saw it: handle,
  /// display name, bio, location, website and avatar URL, copied from the profile
  /// the call already loads, so a link or image cannot be swapped before triage. While
  /// FEATURE_PROFILE_EXTRAS is globally off the reporter sees no website, so none is kept. Retention and access follow
  /// the post evidence: resolved + 90 days, never returned to any client.
  /// Idempotency: the report doc id is derived from (reporter, target_type, target_id), so the same reporter reporting
  /// the same target again is a success with already_reported=true, writing nothing and charging no quota, regardless of
  /// idempotency_key. idempotency_key (required, <= 64 chars) is still validated for contract uniformity.
  /// A new report creates the report doc and charges the quota; a replay does neither. No async work.
  static const reportContent = connect.Spec(
    '/$name/ReportContent',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ReportContentRequest.new,
    dzerothmoderationv1moderation.ReportContentResponse.new,
  );

  /// The caller's own enforcements (enforcements/{id} where uid is the caller), newest first, at most 50: what was
  /// decided, the rule, until when, and the appeal's state. Never names the reporter or the moderator. Not behind
  /// FEATURE_REPORTS, and reachable by a suspended account (it is how the app explains the restriction).
  static const getMyEnforcements = connect.Spec(
    '/$name/GetMyEnforcements',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.GetMyEnforcementsRequest.new,
    dzerothmoderationv1moderation.GetMyEnforcementsResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// Appeal one of the caller's enforcements, once: text is required, 1-1000 code points after NFC and trim (control
  /// characters other than LF => VALIDATION "text"). Someone else's or a missing enforcement => NOT_FOUND. One that
  /// was already appealed => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT, except a retry with the same
  /// idempotency_key, which is a replay. A lifted enforcement cannot be appealed (same error). Reachable by a
  /// suspended account.
  static const submitAppeal = connect.Spec(
    '/$name/SubmitAppeal',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.SubmitAppealRequest.new,
    dzerothmoderationv1moderation.SubmitAppealResponse.new,
  );
}
/// ModerationAdminService is the platform moderators' queue (the moderation console). Every RPC first reads the caller's
/// staff role server-side (staffRoles/{uid}, never anything in the request) and refuses a caller whose role lacks the
/// permission with PERMISSION_DENIED + ERROR_REASON_FORBIDDEN, before any other lookup. Regular users and community
/// moderators are never staff: community moderators keep acting through dzeroth.communities.v1 only. No flag gates this
/// service: until an ADMIN grants a role (`opsctl staff`), no caller passes the role check.
/// A case (moderationCases/{caseId}) groups every report about one target. Its state machine:
///   PENDING -> IN_REVIEW (ClaimCase) -> ACTIONED | DISMISSED (ResolveCase); IN_REVIEW -> PENDING (ReleaseCase or lease expiry);
///   DISMISSED -> PENDING when a new distinct reporter reports it again. APPEALED and APPEAL_RESOLVED are set by appeals.
/// Concurrency: every write carries the case's expected_version; a stale version is ABORTED + ERROR_REASON_MODERATION_CONFLICT and
/// writes nothing, so two moderators can never both act on one case. A claim is a 15-minute lease: another moderator's
/// live claim is FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT. Every state change writes its moderationAudit entry in the
/// same transaction. Reports never trigger an automated takedown: counts and weights only order the queue.
/// Privacy: reporter ids are returned to ADMIN only; a moderator sees each reporter's account age bucket.
abstract final class ModerationAdminService {
  /// Fully-qualified name of the ModerationAdminService service.
  static const name = 'dzeroth.moderation.v1.ModerationAdminService';

  /// The caller's staff role (STAFF_ROLE_NONE for everyone else, never an error), so the client can show the console.
  /// A display hint only: every other RPC checks the role again.
  static const getStaffRole = connect.Spec(
    '/$name/GetStaffRole',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.GetStaffRoleRequest.new,
    dzerothmoderationv1moderation.GetStaffRoleResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// The queue, highest priority first, then oldest first. state is required (UNSPECIFIED => VALIDATION "state");
  /// target_type and severity optionally narrow it. page_size 0 => 25, max 50. page_token is opaque; a malformed one is
  /// VALIDATION "page_token".
  static const listCases = connect.Spec(
    '/$name/ListCases',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ListCasesRequest.new,
    dzerothmoderationv1moderation.ListCasesResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// One case with its reports (newest first, at most 50), the newest report's evidence and the case's audit trail
  /// (newest first, at most 50). Missing => NOT_FOUND.
  static const getCase = connect.Spec(
    '/$name/GetCase',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.GetCaseRequest.new,
    dzerothmoderationv1moderation.GetCaseResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// PENDING -> IN_REVIEW for the caller with a 15-minute lease. The caller's own live claim is renewed. A resolved case
  /// => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT.
  static const claimCase = connect.Spec(
    '/$name/ClaimCase',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ClaimCaseRequest.new,
    dzerothmoderationv1moderation.ClaimCaseResponse.new,
  );

  /// IN_REVIEW -> PENDING. Only the claimant, or an ADMIN, may release a live claim.
  static const releaseCase = connect.Spec(
    '/$name/ReleaseCase',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ReleaseCaseRequest.new,
    dzerothmoderationv1moderation.ReleaseCaseResponse.new,
  );

  /// Close the case with action and a mandatory rule code (1-64 of [A-Z0-9_], else VALIDATION "rule_code"). The case must
  /// be IN_REVIEW and claimed by the caller (else FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT). Every OPEN report of the
  /// case is resolved with it. TAKEDOWN_CONTENT is supported for POST targets (else VALIDATION "action") and hides the
  /// post exactly like `opsctl takedown-post`. idempotency_key (16-64 of [A-Za-z0-9_-]) makes a retry a replay.
  static const resolveCase = connect.Spec(
    '/$name/ResolveCase',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ResolveCaseRequest.new,
    dzerothmoderationv1moderation.ResolveCaseResponse.new,
  );

  /// Enforce against the account behind a case: the reported account (ACCOUNT case) or the owner of the reported
  /// content. kind is WARN, RESTRICT_POSTING, RESTRICT_MESSAGING, LEADERBOARD_DISQUALIFY or SUSPEND_TEMPORARY (BAN is
  /// `opsctl suspend-user`, else VALIDATION "kind"); duration_days is 0 for WARN and one of 1, 3, 7, 30 (90 for
  /// LEADERBOARD_DISQUALIFY too) otherwise, else VALIDATION "duration_days". Needs the enforce_account permission and
  /// the caller's own live claim on the case (FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT otherwise). The
  /// enforcement, the account's restriction summary and the ENFORCEMENT audit entry commit together; an
  /// idempotency_key retry is a replay. A restriction takes effect within 60 s (the per-instance cache).
  static const enforceAccount = connect.Spec(
    '/$name/EnforceAccount',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.EnforceAccountRequest.new,
    dzerothmoderationv1moderation.EnforceAccountResponse.new,
  );

  /// Appeals waiting for a decision, oldest first. page_size 0 => 25, max 50.
  static const listAppeals = connect.Spec(
    '/$name/ListAppeals',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ListAppealsRequest.new,
    dzerothmoderationv1moderation.ListAppealsResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// Decide a PENDING appeal: UPHOLD keeps the enforcement, OVERTURN lifts it (and its restriction) at once. The
  /// moderator who issued the enforcement cannot decide its appeal (FORBIDDEN), unless they are an ADMIN. Deciding an
  /// already decided appeal the same way is a replay; the other way is FAILED_PRECONDITION +
  /// ERROR_REASON_MODERATION_CONFLICT.
  static const resolveAppeal = connect.Spec(
    '/$name/ResolveAppeal',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.ResolveAppealRequest.new,
    dzerothmoderationv1moderation.ResolveAppealResponse.new,
  );

  /// Place or lift content lockdown on a high-risk post (FEATURE_REPORT_INTEGRITY). While locked,
  /// new replies enter PENDING_APPROVAL (capped at 50) and reports are held for operator review.
  static const setContentLockdown = connect.Spec(
    '/$name/SetContentLockdown',
    connect.StreamType.unary,
    dzerothmoderationv1moderation.SetContentLockdownRequest.new,
    dzerothmoderationv1moderation.SetContentLockdownResponse.new,
  );
}
