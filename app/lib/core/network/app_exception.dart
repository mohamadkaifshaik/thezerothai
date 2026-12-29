import 'package:flutter/foundation.dart';

import '../crypto/mls_pair.dart';

/// What a failed connection says when a screen has nothing more exact to say.
const kNetworkFailureMessage =
    'No connection. Check your network and try again.';

/// What a server that answered it is busy says.
const kServerBusyMessage = "We're busy right now. Try again in a moment.";

/// Typed domain errors the UI branches on. Callers must never pattern-match
/// on a raw error message string (see `dzeroth.common.v1.ErrorReason`).
///
/// These mirror `ErrorReason` in `proto/dzeroth/common/v1/common.proto`, plus
/// a couple of transport-level cases (`network`, `unauthenticated`, `unknown`)
/// that never reach the server.
@immutable
sealed class AppException implements Exception {
  const AppException(this.message);

  /// Safe to show to the user as-is.
  final String message;

  @override
  String toString() => message;
}

/// The request body failed server-side validation.
final class ValidationException extends AppException {
  const ValidationException(super.message, {this.field});
  final String? field;
}

/// Short-window token bucket exceeded. Do not auto-retry before
/// [retryAfter] elapses.
///
/// [limitName] is the server's `metadata["limit"]` / `["limit_name"]`
/// E.g. `search_people_daily`, `graph_mutation_daily`; no name for
/// a per-minute bucket.
final class RateLimitedException extends AppException {
  const RateLimitedException(super.message, {this.retryAfter, this.limitName});
  final Duration? retryAfter;
  final String? limitName;

  /// A daily limit (resets at IST midnight): either named `*_daily` or with a
  /// long [retryAfter]. Never "try again in a moment".
  bool get isDaily =>
      (limitName?.endsWith('_daily') ?? false) ||
      (retryAfter != null && retryAfter! > const Duration(minutes: 5));
}

/// A persisted per-user daily quota was reached. The only one the server still
/// emits is `reports` (moderation); the generic copy is a defensive fallback.
final class QuotaExceededException extends AppException {
  const QuotaExceededException(super.message, {this.quota, this.retryAfter});
  final String? quota;
  final Duration? retryAfter;
}

/// The platform is in degraded (readonly/no-media) mode. Show a banner, do
/// not auto-retry.
final class DegradedModeException extends AppException {
  const DegradedModeException(super.message, {this.retryAfter});
  final Duration? retryAfter;
}

/// Missing/invalid Firebase App Check token — usually a client bug or a
/// tampered build. Not user-actionable beyond "update the app".
final class AppCheckRequiredException extends AppException {
  const AppCheckRequiredException(super.message);
}

/// The caller has a Firebase account but has not called CreateProfile yet.
final class ProfileRequiredException extends AppException {
  const ProfileRequiredException(
    super.message, {
    this.fromServerReason = false,
  });

  /// True only when the server attached `ERROR_REASON_PROFILE_REQUIRED`. The
  /// code-only fallback (any FAILED_PRECONDITION without a detail) leaves it
  /// false, so callers that act on "no profile" (account deletion fallback,
  /// L-5) never trigger on an unrelated precondition failure.
  final bool fromServerReason;
}

/// Email must be verified before this action.
final class EmailNotVerifiedException extends AppException {
  const EmailNotVerifiedException(super.message);
}

/// The requested handle is taken.
final class HandleTakenException extends AppException {
  const HandleTakenException(super.message);
}

/// A fixed cap was reached (e.g. following 5,000 accounts) or a cooldown is
/// running (`ChangeHandle`: [quota] `handle_change`, [retryAfter] = time left).
final class LimitReachedException extends AppException {
  const LimitReachedException(
    super.message, {
    this.quota,
    this.retryAfter,
    this.choiceIndex,
    this.max,
  });

  /// The server's `metadata["quota"]`, when it names the limit.
  final String? quota;
  final Duration? retryAfter;

  /// The caller's stored 0-based poll choice from `metadata["choice"]`
  /// (`LIMIT_REACHED` with `limit=poll_vote_changes`);
  /// null otherwise.
  final int? choiceIndex;

  /// The cap itself from `metadata["max"]` (article drafts, scheduled posts);
  /// null from a server that does not send it, so callers keep their own
  /// fallback number.
  final int? max;
}

/// Referenced media is not READY or not owned by the caller.
final class MediaNotReadyException extends AppException {
  const MediaNotReadyException(super.message, {this.mediaId});

  /// The server's `metadata["media_id"]` when it names the offending image.
  final String? mediaId;
}

/// Image checks are temporarily unavailable (FinalizeUpload's screening step failed with no valid assessment: an outage, a timeout).
/// Nothing was published and the upload is kept: the same FinalizeUpload for the same media id can be repeated after [retryAfter]
/// with no re-upload. Never counts against the image's attempts on the server.
final class ScreeningUnavailableException extends AppException {
  const ScreeningUnavailableException(super.message, {this.retryAfter});

  /// The server's `retry_after` (5 s); null when the answer carried none.
  final Duration? retryAfter;
}

/// The same idempotency key was reused with a different request body.
final class IdempotencyKeyReusedException extends AppException {
  const IdempotencyKeyReusedException(super.message);
}

/// What a moderation restriction blocks (`restriction` in the error's
/// metadata). Null on an [AccountRestrictedException] for an account that is
/// suspended by an operator or pending deletion (no metadata).
enum AccountRestriction {
  /// The whole account (a temporary suspension): only Account status, the
  /// appeal and Delete account still work.
  account,

  /// New posts, replies, lists, communities and profile edits.
  posting,

  /// New direct and group messages.
  messaging;

  static AccountRestriction? fromWire(String? value) => switch (value) {
    'account' => account,
    'posting' => posting,
    'messaging' => messaging,
    _ => null,
  };
}

/// The account is suspended or pending deletion, or a moderation decision
/// restricts what this call does ([restriction] until [until]).
final class AccountRestrictedException extends AppException {
  const AccountRestrictedException(
    super.message, {
    this.restriction,
    this.until,
  });

  /// Set only for a moderation restriction (the server's `restriction`).
  final AccountRestriction? restriction;

  /// When [restriction] ends (the server's `until`, RFC 3339), in UTC.
  final DateTime? until;
}

/// What a [ModerationConflictException] is about.
enum ModerationConflict {
  /// The case changed since it was read: reload it, then retry.
  changed,

  /// Another moderator is reviewing it.
  claimed,

  /// It is not in a state that allows this (closed, or not claimed by you).
  state,

  /// A value this build does not know.
  unknown;

  static ModerationConflict fromWire(String? v) => switch (v) {
    'changed' => changed,
    'claimed' => claimed,
    'state' => state,
    _ => unknown,
  };
}

/// A moderator console action lost a race with another moderator or a new
/// report (`MODERATION_CONFLICT`, `metadata["conflict"]`). Never retried as
/// is: the console reloads the case first.
final class ModerationConflictException extends AppException {
  const ModerationConflictException(super.message, this.conflict);

  final ModerationConflict conflict;
}

/// The caller blocks the target (e.g. `Follow`). Unblock first; never
/// auto-unblocked.
final class TargetBlockedException extends AppException {
  const TargetBlockedException(super.message);
}

/// The feature is not enabled for this caller (server feature flag, or not
/// built yet, e.g. follow requests). Hide the feature and refresh
/// `GetMe.enabled_features`; never retry.
///
/// [feature] is the server's `metadata["feature"]`: when set it
/// names the sub-feature (`replies`, `quotes`, `media`) and the client hides
/// only that; when null the whole service is off.
final class FeatureDisabledException extends AppException {
  const FeatureDisabledException(
    super.message, {
    this.feature,
    this.updateRequired = false,
  });
  final String? feature;

  /// True when the server refused only because this app build is below its
  /// version floor (`metadata["update_required"] == "true"`): ask the user to
  /// update (or reload on the web) instead of just hiding the feature.
  final bool updateRequired;
}

/// The action needs an active Plus subscription
/// (`ERROR_REASON_SUBSCRIPTION_REQUIRED`, PERMISSION_DENIED). [feature] names
/// it ("articles"). Show the Plus upsell where Plus can be bought; never retry.
final class SubscriptionRequiredException extends AppException {
  const SubscriptionRequiredException(super.message, {this.feature});
  final String? feature;
}

/// The caller's sign-in is too old for this sensitive call (e.g.
/// `DeleteAccount` and `RequestAccountExport`, `ERROR_REASON_REAUTH_REQUIRED`).
/// Both re-authenticate up front, so this is rare (clock skew). Force an
/// ID-token refresh and retry once with the same idempotency key.
final class ReauthRequiredException extends AppException {
  const ReauthRequiredException(super.message);
}

/// The reply audience policy does not let the caller reply.
///
/// The text is deliberately generic and fixed: it never says why (a block, a
/// follow rule, ...), so the UI cannot reveal who blocks whom. [policy] is the
/// server's `metadata["policy"]`, kept as an opaque string for logs and
/// analytics only; never show it to the user.
final class ReplyNotAllowedException extends AppException {
  const ReplyNotAllowedException({this.policy}) : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage = "You can't reply to this conversation.";

  final String? policy;
}

/// The target account protects its posts (FAILED_PRECONDITION + PROTECTED_ACCOUNT):
/// a Repost or Quote of its post was refused. The text is
/// fixed and generic; never show the server's.
final class ProtectedAccountException extends AppException {
  const ProtectedAccountException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage =
      "You can't repost or quote posts from a protected account.";
}

/// The recipient cannot be messaged (FAILED_PRECONDITION + CANNOT_MESSAGE):
/// blocked either way, not active, outside the messaging
/// rollout, or deleted. The text is fixed and generic; never show the server's.
final class CannotMessageException extends AppException {
  const CannotMessageException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage = "You can't message this account.";
}

/// The poll has closed (FAILED_PRECONDITION + POLL_CLOSED).
/// The caller refreshes the post and shows the final results.
final class PollClosedException extends AppException {
  const PollClosedException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage = 'This poll has ended.';
}

/// The vote the caller sent does not match the one the server holds
/// (FAILED_PRECONDITION + ALREADY_VOTED): a first vote that was already cast, a change sent with a stale `expected_choice`, or
/// a change sent to a server that predates changes. The server's choice is the
/// caller's own, never anyone else's.
final class AlreadyVotedException extends AppException {
  const AlreadyVotedException({this.choiceIndex}) : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage = 'You already voted in this poll.';

  /// The stored 0-based choice from `metadata["choice"]`; null when missing
  /// or not a number (the client then refreshes the post to learn it).
  final int? choiceIndex;
}

/// The resource does not exist (or is hidden from the caller, e.g. blocked).
final class NotFoundException extends AppException {
  const NotFoundException(super.message);
}

/// The caller is not signed in, or their session/App Check token is invalid.
final class UnauthenticatedException extends AppException {
  const UnauthenticatedException(super.message);
}

/// No network connectivity, or the API/Cloud Run instance is unreachable or
/// busy. The request may have landed: it is sent again under the same key.
final class NetworkException extends AppException {
  const NetworkException(super.message, {this.retryAfter});

  /// Set when the server answered that it is busy: not before this.
  final Duration? retryAfter;
}

/// The server could not check the caller's subscription, so it did not do an
/// action that needs Plus (UNAVAILABLE, `metadata["unavailable"] ==
/// "subscription"`). Nothing was created. Never "you need Plus". A
/// [NetworkException], so whatever retries one retries this too.
final class SubscriptionCheckUnavailableException extends NetworkException {
  const SubscriptionCheckUnavailableException(
    super.message, {
    super.retryAfter,
  });
}

/// A photo upload to storage did not complete (the signed URL expired or was
/// refused, or storage had a transient fault). Retrying re-signs the URLs
/// under the same key; it never burns upload quota. Already reported where it
/// was detected, so callers must not report it again.
final class UploadInterruptedException extends AppException {
  const UploadInterruptedException(super.message);
}

/// The API is paused: Google's front end refused the call with HTTP 403 and no
/// Connect error body (the public invoker was removed). Never a
/// permission problem of the caller. The app shows the "service paused" screen until a re-check succeeds.
final class ServicePausedException extends AppException {
  const ServicePausedException([super.message = userMessage]);

  static const userMessage =
      'The service is temporarily paused. Please try again later.';
}

/// Anything else (mapped from an unrecognized Connect `Code`).
final class UnknownApiException extends AppException {
  const UnknownApiException(super.message);
}

/// An encrypted send or commit was built on an epoch the server has moved
/// past (FAILED_PRECONDITION + STALE_EPOCH). [generation] and [epoch] are the
/// server's current pair; both are 0 when the metadata is missing or unusable
/// ([pair] is then null). [conversationId] is set only for a send addressed by
/// recipient (32 lower-case hex, else null).
final class StaleEpochException extends AppException {
  const StaleEpochException(
    super.message, {
    required this.generation,
    required this.epoch,
    this.conversationId,
  });

  final int generation;
  final int epoch;
  final String? conversationId;

  MlsPair? get pair => generation == 0 ? null : MlsPair(generation, epoch);
}

/// A plaintext send to a conversation that is end-to-end encrypted
/// (FAILED_PRECONDITION + ENCRYPTION_REQUIRED). [conversationId] as for
/// [StaleEpochException].
final class EncryptionRequiredException extends AppException {
  const EncryptionRequiredException(super.message, {this.conversationId});

  final String? conversationId;
}

/// This device's key id was removed from the account by another device
/// (FAILED_PRECONDITION + DEVICE_REMOVED, KeyService). Never retried with the same
/// id. The text is fixed and carries no identifiers; never show the server's.
final class DeviceRemovedException extends AppException {
  const DeviceRemovedException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage = 'This device was removed from your account.';
}

/// This session signed in before the account's session cut: a device was removed
/// from the account on another device (UNAUTHENTICATED + SESSION_ENDED, any RPC).
/// The text is fixed (removal-server-design §4) and carries no identifiers; never
/// show the server's. `SessionEndedInterceptor` (session_ended.dart) refreshes
/// the token and retries once before it reports the end; the auth bloc then
/// signs out as a lost session (the vault is kept), once per burst.
final class SessionEndedException extends AppException {
  const SessionEndedException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage =
      'You were signed out because a device was removed from your account. '
      'Sign in again to continue.';
}

/// The account has a session cut (a device removal or a removed sign-in
/// method), and this session signed in with a method the account has not
/// confirmed (FAILED_PRECONDITION + `ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED`).
/// The text is fixed and carries no identifiers; never show the server's, and
/// never auto-sign-out in a loop.
final class SignInMethodUnconfirmedException extends AppException {
  const SignInMethodUnconfirmedException() : super(userMessage);

  /// The only text ever shown for this error.
  static const userMessage =
      'You removed a device, so this account only accepts the sign-in methods '
      'you have confirmed. Sign in with a confirmed method and confirm this '
      'one in Settings.';
}

/// Why a role-gated community action was refused (PERMISSION_DENIED +
/// FORBIDDEN; the server's `metadata["reason"]`).
enum CommunityForbiddenReason {
  /// A BANNED user joins or posts.
  banned('banned', "You're banned from this community."),

  /// A non-member (or banned user) posts or replies.
  notMember('not_member', 'Only members of this community can do that.'),

  /// Hide, restore, ban, unban or read the moderation log without being a
  /// moderator.
  notModerator('not_moderator', 'Only moderators can do that.'),

  /// Edit the community, appoint moderators, or act on the owner or on a
  /// moderator without being the owner.
  notOwner('not_owner', 'Only the community owner can do that.'),

  /// CreateCommunity by a caller outside the creators list.
  notCreator(
    'not_creator',
    "Creating communities isn't available for your account yet.",
  ),

  /// CreateCommunity in open mode by an account younger than the minimum age
  /// (7 days); [CommunityForbiddenException.eligibleAt] says when it can.
  accountTooNew(
    'account_too_new',
    'New accounts can create a community after 7 days.',
  ),

  /// A non-member reads a private community's posts or members.
  privateCommunity(
    'private_community',
    'This community is private. Only members can see its posts and members.',
  ),

  /// Hiding a reply in someone else's conversation (`SetReplyHidden`).
  notAuthor(
    'not_author',
    'Only the person who started this conversation can do that.',
  ),

  /// A reason this build does not know (a newer server). Safe generic text;
  /// never "restricted".
  unknown('', "You can't do that in this community.");

  const CommunityForbiddenReason(this.wire, this.userMessage);

  /// The `metadata["reason"]` value.
  final String wire;

  /// The only text ever shown for this reason (fixed; never the server's).
  final String userMessage;

  static CommunityForbiddenReason fromWire(String? reason) {
    for (final r in values) {
      if (r != unknown && r.wire == reason) return r;
    }
    return unknown;
  }
}

/// A community action the caller's role does not allow (PERMISSION_DENIED +
/// `ERROR_REASON_FORBIDDEN`). Never an account suspension (that
/// is [AccountRestrictedException]). Do not retry; the text is fixed per
/// [reason].
final class CommunityForbiddenException extends AppException {
  CommunityForbiddenException(this.reason, {this.eligibleAt})
    : super(reason.userMessage);
  final CommunityForbiddenReason reason;

  /// For [CommunityForbiddenReason.accountTooNew]: when the account can
  /// create a community (`metadata["eligible_at"]`, UTC); null when absent or
  /// unparseable.
  final DateTime? eligibleAt;
}

/// Why a community write conflicts with the community's state or a held role
/// (FAILED_PRECONDITION + COMMUNITY_STATE; `metadata["reason"]`).
enum CommunityStateReason {
  /// The owner leaves (the owner cannot leave).
  owner(
    'owner',
    "The owner can't leave their community. Make a moderator the owner "
        'first, from Members.',
  ),

  /// The owner bans a moderator (remove the role first).
  moderator('moderator', 'Remove their moderator role before banning them.'),

  /// A write to an ARCHIVED community.
  communityArchived(
    'community_archived',
    'This community is archived, so it is read-only.',
  ),

  /// A post of a private community is reposted, quoted or shared.
  privateCommunity(
    'private_community',
    "Posts in a private community can't be shared outside it.",
  ),

  /// A reply, repost, quote or share of a post its community has not
  /// approved (yet).
  postPending(
    'post_pending',
    "This post is waiting for approval, so it can't be shared or replied to "
        'yet.',
  ),

  /// A reason this build does not know. Safe generic text; never the
  /// profile-required flow.
  unknown('', "This community can't be changed right now.");

  const CommunityStateReason(this.wire, this.userMessage);

  final String wire;

  /// The only text ever shown for this reason.
  final String userMessage;

  static CommunityStateReason fromWire(String? reason) {
    for (final r in values) {
      if (r != unknown && r.wire == reason) return r;
    }
    return unknown;
  }
}

/// A write that conflicts with the community's state or a role held in it
/// (FAILED_PRECONDITION + `ERROR_REASON_COMMUNITY_STATE`). Never
/// a missing profile ([ProfileRequiredException]). Do not retry.
final class CommunityStateException extends AppException {
  CommunityStateException(this.reason) : super(reason.userMessage);
  final CommunityStateReason reason;
}

/// The `metadata["reason"]` of a group action only its admins may do
/// (PERMISSION_DENIED with `ErrorReason` UNSPECIFIED).
const kNotGroupAdminReason = 'not_group_admin';

/// A write the subject's current state, or the caller's role in it
/// ([kNotGroupAdminReason]), refuses (FAILED_PRECONDITION with
/// `ErrorReason` UNSPECIFIED and `metadata["reason"]`): the beacons backend's
/// `full`, `ended`, `cancelled`, `already_requested`, `not_requested`,
/// `not_participant`, `organiser`. Never a missing profile
/// ([ProfileRequiredException]). The feature's `*_error_messages.dart` gives
/// each reason its fixed text; an unknown reason gets a generic one. Do not
/// retry.
final class StateConflictException extends AppException {
  const StateConflictException(this.reason)
    : super('The current state does not allow that.');

  /// The server's `metadata["reason"]` (never shown as is).
  final String reason;
}

extension PageTokenRefusal on AppException {
  /// The server no longer takes the page token (it expired after a day, or is
  /// not the caller's): asking with it again never works, page 1 does.
  bool get refusedPageToken =>
      this is ValidationException &&
      (this as ValidationException).field == 'page_token';
}
