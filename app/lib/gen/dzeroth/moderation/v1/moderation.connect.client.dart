//
//  Generated code. Do not modify.
//  source: dzeroth/moderation/v1/moderation.proto
//

import "package:connectrpc/connect.dart" as connect;
import "moderation.pb.dart" as dzerothmoderationv1moderation;
import "moderation.connect.spec.dart" as specs;

extension type ModerationServiceClient (connect.Transport _transport) {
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
  Future<dzerothmoderationv1moderation.ReportContentResponse> reportContent(
    dzerothmoderationv1moderation.ReportContentRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationService.reportContent,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's own enforcements (enforcements/{id} where uid is the caller), newest first, at most 50: what was
  /// decided, the rule, until when, and the appeal's state. Never names the reporter or the moderator. Not behind
  /// FEATURE_REPORTS, and reachable by a suspended account (it is how the app explains the restriction).
  Future<dzerothmoderationv1moderation.GetMyEnforcementsResponse> getMyEnforcements(
    dzerothmoderationv1moderation.GetMyEnforcementsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationService.getMyEnforcements,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Appeal one of the caller's enforcements, once: text is required, 1-1000 code points after NFC and trim (control
  /// characters other than LF => VALIDATION "text"). Someone else's or a missing enforcement => NOT_FOUND. One that
  /// was already appealed => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT, except a retry with the same
  /// idempotency_key, which is a replay. A lifted enforcement cannot be appealed (same error). Reachable by a
  /// suspended account.
  Future<dzerothmoderationv1moderation.SubmitAppealResponse> submitAppeal(
    dzerothmoderationv1moderation.SubmitAppealRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationService.submitAppeal,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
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
extension type ModerationAdminServiceClient (connect.Transport _transport) {
  /// The caller's staff role (STAFF_ROLE_NONE for everyone else, never an error), so the client can show the console.
  /// A display hint only: every other RPC checks the role again.
  Future<dzerothmoderationv1moderation.GetStaffRoleResponse> getStaffRole(
    dzerothmoderationv1moderation.GetStaffRoleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.getStaffRole,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The queue, highest priority first, then oldest first. state is required (UNSPECIFIED => VALIDATION "state");
  /// target_type and severity optionally narrow it. page_size 0 => 25, max 50. page_token is opaque; a malformed one is
  /// VALIDATION "page_token".
  Future<dzerothmoderationv1moderation.ListCasesResponse> listCases(
    dzerothmoderationv1moderation.ListCasesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.listCases,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// One case with its reports (newest first, at most 50), the newest report's evidence and the case's audit trail
  /// (newest first, at most 50). Missing => NOT_FOUND.
  Future<dzerothmoderationv1moderation.GetCaseResponse> getCase(
    dzerothmoderationv1moderation.GetCaseRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.getCase,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// PENDING -> IN_REVIEW for the caller with a 15-minute lease. The caller's own live claim is renewed. A resolved case
  /// => FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT.
  Future<dzerothmoderationv1moderation.ClaimCaseResponse> claimCase(
    dzerothmoderationv1moderation.ClaimCaseRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.claimCase,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// IN_REVIEW -> PENDING. Only the claimant, or an ADMIN, may release a live claim.
  Future<dzerothmoderationv1moderation.ReleaseCaseResponse> releaseCase(
    dzerothmoderationv1moderation.ReleaseCaseRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.releaseCase,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Close the case with action and a mandatory rule code (1-64 of [A-Z0-9_], else VALIDATION "rule_code"). The case must
  /// be IN_REVIEW and claimed by the caller (else FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT). Every OPEN report of the
  /// case is resolved with it. TAKEDOWN_CONTENT is supported for POST targets (else VALIDATION "action") and hides the
  /// post exactly like `opsctl takedown-post`. idempotency_key (16-64 of [A-Za-z0-9_-]) makes a retry a replay.
  Future<dzerothmoderationv1moderation.ResolveCaseResponse> resolveCase(
    dzerothmoderationv1moderation.ResolveCaseRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.resolveCase,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Enforce against the account behind a case: the reported account (ACCOUNT case) or the owner of the reported
  /// content. kind is WARN, RESTRICT_POSTING, RESTRICT_MESSAGING, LEADERBOARD_DISQUALIFY or SUSPEND_TEMPORARY (BAN is
  /// `opsctl suspend-user`, else VALIDATION "kind"); duration_days is 0 for WARN and one of 1, 3, 7, 30 (90 for
  /// LEADERBOARD_DISQUALIFY too) otherwise, else VALIDATION "duration_days". Needs the enforce_account permission and
  /// the caller's own live claim on the case (FAILED_PRECONDITION + ERROR_REASON_MODERATION_CONFLICT otherwise). The
  /// enforcement, the account's restriction summary and the ENFORCEMENT audit entry commit together; an
  /// idempotency_key retry is a replay. A restriction takes effect within 60 s (the per-instance cache).
  Future<dzerothmoderationv1moderation.EnforceAccountResponse> enforceAccount(
    dzerothmoderationv1moderation.EnforceAccountRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.enforceAccount,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Appeals waiting for a decision, oldest first. page_size 0 => 25, max 50.
  Future<dzerothmoderationv1moderation.ListAppealsResponse> listAppeals(
    dzerothmoderationv1moderation.ListAppealsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.listAppeals,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Decide a PENDING appeal: UPHOLD keeps the enforcement, OVERTURN lifts it (and its restriction) at once. The
  /// moderator who issued the enforcement cannot decide its appeal (FORBIDDEN), unless they are an ADMIN. Deciding an
  /// already decided appeal the same way is a replay; the other way is FAILED_PRECONDITION +
  /// ERROR_REASON_MODERATION_CONFLICT.
  Future<dzerothmoderationv1moderation.ResolveAppealResponse> resolveAppeal(
    dzerothmoderationv1moderation.ResolveAppealRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.resolveAppeal,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Place or lift content lockdown on a high-risk post (FEATURE_REPORT_INTEGRITY). While locked,
  /// new replies enter PENDING_APPROVAL (capped at 50) and reports are held for operator review.
  Future<dzerothmoderationv1moderation.SetContentLockdownResponse> setContentLockdown(
    dzerothmoderationv1moderation.SetContentLockdownRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.ModerationAdminService.setContentLockdown,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
