//
//  Generated code. Do not modify.
//  source: dzeroth/identity/v1/identity.proto
//

import "package:connectrpc/connect.dart" as connect;
import "identity.pb.dart" as dzerothidentityv1identity;
import "identity.connect.spec.dart" as specs;

extension type IdentityServiceClient (connect.Transport _transport) {
  /// Creates the caller's profile after Firebase sign-up. Idempotent by uid: a replay returns the existing profile.
  /// Transaction: read users/{uid} + handles/{h}; create users, handles, graph.
  /// Needs a verified identity (Google, Apple or a password account with a verified email),
  /// else FAILED_PRECONDITION + EMAIL_NOT_VERIFIED.
  Future<dzerothidentityv1identity.CreateProfileResponse> createProfile(
    dzerothidentityv1identity.CreateProfileRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.createProfile,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Handle availability check for the sign-up form. In-memory rate limited (20/min/uid); there is no daily cap, so
  /// only the per-minute bucket can reject.
  /// Needs a verified identity: a password account whose email is unverified, and any sign-in other than Google,
  /// Apple or verified password, gets FAILED_PRECONDITION + EMAIL_NOT_VERIFIED before any lookup
  /// (and before any rate limiter). The client shows the "verify your email" banner and refreshes the ID token.
  /// "Taken" is reported even when the handle's owner blocked the caller (accepted residual).
  /// Free handles are negatively cached 10 s per instance (a just-freed handle may read "taken" for <= 60 s).
  Future<dzerothidentityv1identity.CheckHandleAvailabilityResponse> checkHandleAvailability(
    dzerothidentityv1identity.CheckHandleAvailabilityRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.checkHandleAvailability,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Up to 5 free handles to offer when the handle the caller chose is taken (sign-up and Change handle). Read-only.
  /// Gated by FEATURE_HANDLE_SUGGESTIONS (FEATURE_DISABLED feature=handle_suggestions while off) and shares the
  /// CheckHandleAvailability limiter bucket and its verified-identity gate. Candidates are derived from the input
  /// (suffixes such as "name2" or "name_2"), each checked with the same format and reserved rules, and never equal the
  /// input. Reads: at most one batched handles lookup over at most 12 candidates per call; no negative cache is used.
  Future<dzerothidentityv1identity.SuggestHandlesResponse> suggestHandles(
    dzerothidentityv1identity.SuggestHandlesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.suggestHandles,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's own profile + account state. users/{uid} instance-cached 60 s (updated in place on own writes).
  /// unread_notification_count: the notifications with createdAt > users.notificationsSeenAt that ListNotifications
  /// would show by its block and mute rule: a row whose displayed actor the caller blocks or mutes, or who blocks the
  /// caller (including the blocked-by overflow lookup), is not counted. It does NOT apply ListNotifications' account
  /// status rule, so a row whose actor is no longer ACTIVE still counts until it is purged. Capped at 100, cached 30 s;
  /// a failed count answers 0 (not cached) and GetMe still answers.
  /// Rate limit: its own per-user bucket, RATE_LIMIT_GET_ME_PER_MIN (default 60/min per instance); no daily cap.
  /// enabled_features comes from server env config, with no lookup.
  /// pending_follow_request_count: for a protected caller only, a count() aggregation on followRequests
  /// where followeeId == caller, cached 30 s; every other caller gets 0 without a lookup. A
  /// failed count leaves it 0 and GetMe still answers.
  /// unread_conversation_count: only when FEATURE_MESSAGING is on for the caller, a count() aggregation
  /// on users/{uid}/dmInbox where unreadCount > 0, Limit 100, cached 30 s; no lookup otherwise.
  /// home_tabs: from users/{uid}, already read, so no lookup.
  Future<dzerothidentityv1identity.GetMeResponse> getMe(
    dzerothidentityv1identity.GetMeRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.getMe,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Public profile by id or handle. Returns NOT_FOUND if the target blocked the caller, byte-identical to the
  /// error for a missing user (no existence leak). The check uses the caller's own graph (blockedBy).
  /// A caller who blocks the target still gets the profile (so they can unblock).
  /// A protected account's profile is returned to every caller with every field, is_private and the
  /// counts included, except pinned_post_id, which is empty unless the caller is the account or follows it (0 extra
  /// reads: the follow bit comes from the caller's cached graph).
  /// Reads: handles (if by handle) + users + caller graph; all instance-cached 60 s; a handle that doesn't exist is
  /// negatively cached 10 s.
  Future<dzerothidentityv1identity.GetProfileResponse> getProfile(
    dzerothidentityv1identity.GetProfileRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.getProfile,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Partial update; only fields that are set are changed. Naturally idempotent (sets values).
  /// A change to display_name or avatar enqueues the author-snapshot refresh job:
  /// async <= 100 post writes.
  /// Private accounts: is_private=true needs FEATURE_PRIVATE_ACCOUNTS (wire name
  /// "private_accounts") on for the caller, else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] =
  /// "private_accounts", writing nothing, checked before any read; a request that sets it with other fields is refused whole
  /// while the flag is off for the caller. is_private=false is accepted from any caller whatever the flag, globally off
  /// included. A changed is_private runs one transaction that reads users and the protected-author set fresh
  /// and writes isPrivate and the set (add or remove the uid); it does not touch quotas/{uid}.
  /// A value equal to the stored one writes nothing. Protecting
  /// while PROTECTED_AUTHORS_MAX (20,000) accounts are protected => FAILED_PRECONDITION + LIMIT_REACHED,
  /// metadata["limit"] = "private_accounts", writing nothing. No post is rewritten (there is no visibility job): every
  /// read path applies the new setting at once on the instance that committed it and within 60 s on the others.
  /// Existing followers stay. After an unprotect commit the server publishes one privacy_public job (the jobs topic)
  /// that accepts every pending follow request (in pages of 100),
  /// so the request path does none of that work; a failed publish is logged at ERROR. A toggle enqueues no
  /// author-snapshot job.
  /// Profile extras: setting location, website or pinned_post_id
  /// (any non-empty value, whitespace-only included) needs FEATURE_PROFILE_EXTRAS (wire name "profile_extras") on for the
  /// caller; otherwise FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "profile_extras", writing nothing, checked
  /// before validation. A request from outside the cohort that mixes a clear with a set is refused whole. The exact
  /// string "" is a clear (location or website emptied, pin removed) and is accepted from any
  /// authenticated caller whatever the flag, globally off included, and is handled like a bio edit. While the flag
  /// is globally off the response omits website and pinned_post_id (Profile). DEGRADED_MODE=readonly still refuses the
  /// write. The display_name, bio and avatar path is unchanged. A location, website or pin change does not enqueue the author-snapshot job
  /// (none of them is in AuthorSnapshot). Field rules are on the request fields.
  /// A request that changes nothing writes nothing. Per-uid daily call cap
  /// PROFILE_UPDATES_PER_DAY, 100 calls/uid/IST day per instance (600 with 6) => RATE_LIMITED,
  /// metadata["limit"] = "profile_update_daily", retry_after = time to IST midnight, before any lookup.
  /// Replaced and removed images: a commit that replaced or removed the avatar
  /// hands the old image to a best-effort retire step after the commit (the old URLs come from the document the
  /// transaction read, and at most 1 Pub/Sub publish goes out); a failed hand-over is logged at ERROR and the image stays until account deletion.
  /// The async job (kind profile_media_retired on the jobs topic) runs once per
  /// image, and deletes the old public objects 24-48 h later through a bucket lifecycle rule, only while
  /// PROFILE_MEDIA_RETIRE allows it (off by default; all for avatars). A retired image can never be set
  /// again: it answers MEDIA_NOT_READY like any unusable id.
  Future<dzerothidentityv1identity.UpdateProfileResponse> updateProfile(
    dzerothidentityv1identity.UpdateProfileRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.updateProfile,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Rename. Transaction: read users + handles/{new}; create handles/{new}, delete handles/{old}, update users.
  /// Cooldown 7 days (config HANDLE_CHANGE_COOLDOWN). Enqueues the author-snapshot refresh job.
  Future<dzerothidentityv1identity.ChangeHandleResponse> changeHandle(
    dzerothidentityv1identity.ChangeHandleRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.changeHandle,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Irreversible account deletion of the caller's own account. The uid always comes from the ID token; the
  /// request has no uid field and must never get one. Requires a recent sign-in: ID token auth_time older than
  /// ACCOUNT_DELETE_REAUTH_MAX_AGE (5 min) or missing => FAILED_PRECONDITION + ERROR_REASON_REAUTH_REQUIRED, writing nothing.
  /// ACTIVE and SUSPENDED callers may both delete: this is the only RPC the account-status interceptor
  /// lets a SUSPENDED or DELETING caller through to.
  /// Sync part: one transaction reads users/{uid} fresh and sets status = DELETING, updatedAt, deletionRequestedAt and
  /// deletionJob{seq: 0} (no job doc); after the commit it publishes {kind: account_delete, uid, seq: 0} to the
  /// `jobs` Pub/Sub topic. A failed publish still returns success: a replay or the daily backstop re-publishes.
  /// Replay: a caller already DELETING (same or new idempotency_key) gets the stored deletion_requested_at and writes nothing,
  /// and the current job seq is re-published (deduped by the job).
  /// The job (`/internal/pubsub/jobs`, self-chaining, <= 20 s of work per delivery) disables the Firebase Auth user and
  /// revokes refresh tokens on its first delivery, waits until 120 s after deletionRequestedAt, then
  /// deletes posts, the social graph, later-slice data, exports, handle and the quotas doc in batches of <= 500, then the
  /// Firebase Auth user, and users/{uid} last. Reference account (300 posts, 100 following, 100 followers) completes in
  /// about 3-5 minutes. Existing ID tokens stay valid up to 1 h but are rejected by the interceptor.
  /// Only the per-minute default bucket limits it (no daily cap). DEGRADED_MODE=readonly rejects it; a
  /// started deletion still finishes.
  Future<dzerothidentityv1identity.DeleteAccountResponse> deleteAccount(
    dzerothidentityv1identity.DeleteAccountRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.deleteAccount,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Starts a data export of the caller's own account. Doc id = hash(uid, idempotency_key), so a replay with the same key
  /// returns the same export and status. One export runs at a time per user: while one is PENDING (and under 24 h old),
  /// a request with a new key returns that export, so export_id may belong to an earlier request; that key starts its own
  /// export if retried after that one finished. After the commit it publishes {kind: account_export, export_id} to the
  /// `jobs` topic; one delivery writes a single JSON file (account, profile, graph, posts; never who blocked you) to the
  /// private `<project>-exports` bucket and sets READY, usually within a minute.
  /// Requires a recent sign-in, like DeleteAccount: ID token auth_time older than ACCOUNT_DELETE_REAUTH_MAX_AGE (5 min)
  /// or missing => FAILED_PRECONDITION + ERROR_REASON_REAUTH_REQUIRED, writing nothing; also on a replay.
  /// GetAccountExport is not gated, so polling and the download keep working after the window.
  /// Only the per-minute default bucket limits it (no daily cap). The transaction reads and touches quotas/{uid}
  /// without counting anything, so two racing requests conflict and the loser replays the winner's export.
  /// DEGRADED_MODE=readonly rejects it.
  Future<dzerothidentityv1identity.RequestAccountExportResponse> requestAccountExport(
    dzerothidentityv1identity.RequestAccountExportRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.requestAccountExport,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Export status; when READY returns a fresh 15-minute signed GET URL (signed per call, never stored or logged).
  /// NOT_FOUND, byte-identical in every case, when the export doesn't exist, belongs to another user, or is past
  /// expires_at (even if the TTL or bucket lifecycle has not deleted it yet).
  /// Only the per-minute default bucket limits it (no daily cap).
  Future<dzerothidentityv1identity.GetAccountExportResponse> getAccountExport(
    dzerothidentityv1identity.GetAccountExportRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.getAccountExport,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// F2 Creator Studio insights: the caller's own daily stats over the last window_days IST days (today included) and
  /// the window before it, plus up to 5 of the caller's posts by lifetime view count. Caller only: there is no target
  /// field, so nobody can read another account's insights. Not affected by whether view counts are shown publicly.
  /// Gated by FEATURE_CREATOR_INSIGHTS on for the caller: off is FAILED_PRECONDITION + FEATURE_DISABLED with metadata
  /// feature=creator_insights, before any Firestore read.
  /// Data: users/{uid}/dailyStats/{yyyymmdd IST}_{shard} {impressions, engagements, followersGained, followersLost}, written by
  /// the view rollup (impressions, about every 15 minutes), likes, reposts, replies and quotes received from other
  /// accounts (engagements; an undo subtracts on the day of the undo) and follows (gained and lost). Docs expire 400
  /// days after their day. Stats are only collected while the flag is not globally off.
  /// Reads: one range query over the 2 x window_days days, one read per stored shard doc (each day is up to 4 docs; at
  /// most 224 at the default, usually far fewer), plus one top-posts query (Limit 5). When the
  /// top-posts index is missing, top_posts is empty and the rest still answers.
  /// Rate limit: its own per-user bucket, RATE_LIMIT_CREATOR_INSIGHTS_PER_MIN (default 10/min per instance); no daily cap.
  Future<dzerothidentityv1identity.GetCreatorInsightsResponse> getCreatorInsights(
    dzerothidentityv1identity.GetCreatorInsightsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.getCreatorInsights,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// ListSignInMethods lists the sign-in methods linked to the caller's account that can sign in to Dzeroth
  /// (google.com, apple.com, password), each with whether the account trusts it. Behind FEATURE_SIGN_IN_METHODS.
  /// 1 Firebase Auth read, at most 1 Firestore read, no writes. The list has at most 3 entries; next_cursor is always "".
  Future<dzerothidentityv1identity.ListSignInMethodsResponse> listSignInMethods(
    dzerothidentityv1identity.ListSignInMethodsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.listSignInMethods,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// ConfirmSignInMethods marks the given methods as the account's own. It needs a recent sign-in
  /// (ACCOUNT_DELETE_REAUTH_MAX_AGE, else REAUTH_REQUIRED) with a method that is already confirmed (else
  /// SIGN_IN_METHOD_UNCONFIRMED). Refs not linked to the account right now are ignored.
  Future<dzerothidentityv1identity.ConfirmSignInMethodsResponse> confirmSignInMethods(
    dzerothidentityv1identity.ConfirmSignInMethodsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.confirmSignInMethods,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// RemoveSignInMethod unlinks one method from the account in Firebase Auth. It then ends every other session (a new
  /// session cut at this session's sign-in time, and a refresh-token revoke), so a session that signed in with the
  /// removed method stops. It needs a recent sign-in with a confirmed method. It refuses the method this session signed
  /// in with and the account's last method that can sign in (FAILED_PRECONDITION). A retry is safe: a method that is
  /// already gone is skipped, and the cut and revoke run again.
  Future<dzerothidentityv1identity.RemoveSignInMethodResponse> removeSignInMethod(
    dzerothidentityv1identity.RemoveSignInMethodRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.removeSignInMethod,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// EndOtherSessions ends every session of the caller's account that signed in before this one: it advances
  /// users/{uid}.sessionsValidAfter to max(stored, this token's auth_time), so those sessions get UNAUTHENTICATED +
  /// SESSION_ENDED on every RPC until they sign in again (another server instance may accept them for up to 60 s).
  /// This session is kept. It does not revoke refresh tokens: the app calls it right after a Firebase password change,
  /// which already revoked every other session's refresh token, and only the API's own cut was missing.
  /// Needs a recent sign-in (ACCOUNT_DELETE_REAUTH_MAX_AGE, else FAILED_PRECONDITION + REAUTH_REQUIRED) and a token
  /// that Firebase has not revoked since it was minted (checked against Firebase Auth on every call). Idempotent: the
  /// cut only moves forward, so a retry writes nothing. 1 Auth read, 1 Firestore transaction (1 read, at most 1 write).
  /// Writes one PII-safe auth_event=sessions_ended audit line with the reason.
  Future<dzerothidentityv1identity.EndOtherSessionsResponse> endOtherSessions(
    dzerothidentityv1identity.EndOtherSessionsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.endOtherSessions,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// ListSessions is where the caller's account is signed in: the sessions GetMe has seen in the last 90 days that were
  /// not ended, this one first, then by last use. Nothing but the kind of app and two dates is kept of a session: no
  /// address, no place, no device name. FEATURE_DEVICE_SIGN_OUT. No extra Firestore read (the cached profile, up to 60 s old).
  Future<dzerothidentityv1identity.ListSessionsResponse> listSessions(
    dzerothidentityv1identity.ListSessionsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.listSessions,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// EndSession ends one other session of the account: from then on it gets UNAUTHENTICATED + SESSION_ENDED on every RPC
  /// (another server instance may accept it for up to 60 s), and the account's push registrations are dropped, so that
  /// device gets no more notifications (the others register again on their next start). Rules as EndOtherSessions.
  /// The caller's own session is refused (VALIDATION "session_id"); one that is unknown or already ended is a no-op.
  /// LIMIT_REACHED "ended_sessions" once 40 are kept: EndOtherSessions clears them. 1 Auth read, 1 Firestore transaction
  /// (1 read, at most 1 write). Writes one PII-safe auth_event=session_ended audit line.
  Future<dzerothidentityv1identity.EndSessionResponse> endSession(
    dzerothidentityv1identity.EndSessionRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.IdentityService.endSession,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
