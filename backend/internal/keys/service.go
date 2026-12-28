package keys

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"connectrpc.com/connect"
	"golang.org/x/sync/errgroup"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ratelimit"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Request-line fields: enums and counts only, never a device id, a key or a key package.
const (
	fieldOp          = "keys_op"
	fieldOutcome     = "outcome"
	fieldDevices     = "device_count"
	fieldPackages    = "package_count"
	fieldPoolCount   = "pool_count"
	fieldLastResort  = "has_last_resort"
	fieldUsers       = "user_count"
	fieldLRUsed      = "last_resort_count"
	fieldReason      = "remove_reason"
	outcomeDone      = "done"
	outcomeNoop      = "noop"
	outcomeRejected  = "rejected:"
	rejectValidation = "validation"
)

// MaxLookupUsers is the most user ids one GetDevices takes.
const MaxLookupUsers = 10

// lookupFanout bounds the concurrent device queries of one GetDevices (at most MaxLookupUsers in all).
const lookupFanout = 4

// LimitClaimsPerTargetDaily is the limit_name (RATE_LIMITED metadata["limit"]) of the per-(caller, target) daily cap on
// ClaimKeyPackages (KEYS_CLAIMS_PER_TARGET_PER_DAY).
const LimitClaimsPerTargetDaily = "keys_claims_per_target_daily"

// RevokesPerCutPerDay is the per-(uid, cut) IST-day cap on the REMOTE removal's refresh-token revoke (H1 review L6,
// fix round 2). A thief holding a stolen refresh token can remove arbitrary unknown device ids under one sign-in (one
// auth_time = one cut); capping per (uid, cut) stops that at 3 without blocking the owner's later sign-in and newer cut.
// Not configurable and always applies alongside the per-uid backstop (KEYS_SESSION_REVOKES_PER_DAY).
// Owner layout follow-up: storing lastRevokedCut on users/{uid} would make a single-cut revoke once-ever across
// instances; until then this cap is in-memory and per instance.
const RevokesPerCutPerDay int64 = 3

// ClaimCaps are the daily caps on Claim per (caller, target), both keyed by claimCapKey and both reported as
// LimitClaimsPerTargetDaily. A nil one leaves its claims uncapped (the composition root always sets both).
type ClaimCaps struct {
	// Others counts the claims of another person's devices (KEYS_CLAIMS_PER_TARGET_PER_DAY). A claimed package nobody
	// joins with stays in the target device's state for 45 days, about 10 KiB each, so this is what keeps one account
	// from filling another's device.
	Others *ratelimit.DailyCap
	// Own counts the claims of the caller's own other devices (KEYS_OWN_CLAIMS_PER_DAY): every new chat makes one.
	Own *ratelimit.DailyCap
}

func (c ClaimCaps) of(self bool) *ratelimit.DailyCap {
	if self {
		return c.Own
	}
	return c.Others
}

// Deps wires the service. A nil Permission refuses every other user; a nil Flags is off for every target.
type Deps struct {
	Repo       Repo
	Now        func() time.Time
	Permission Permission
	Flags      FlagChecker
	ClaimCaps  ClaimCaps
	// ChargeLookups reserves one unit per validated target before any permission or device read.
	ChargeLookups func(context.Context, string, int) error
	// ConversationID is messaging.ConversationID, injected by the composition root (keys never imports messaging).
	// Required: newKeysModule fails when nil. A service built without it answers "" as the conversation id of a claim.
	ConversationID func(callerUID, targetUID string) string
	// Log receives panics on the lookup's worker goroutines (default slog.Default()).
	Log *slog.Logger
	// ReauthMaxAge is ACCOUNT_DELETE_REAUTH_MAX_AGE (config.AccountDeleteReauthMaxAge): how recent the caller's sign-in
	// must be for a REMOTE removal of an id not yet marked. Zero refuses every such removal (fail closed).
	ReauthMaxAge time.Duration
	// Sessions is identity's session cut (SessionCutter), injected by the composition root; newKeysModule fails when nil.
	// A cut that is due with no Sessions wired is an error, never a silent success.
	Sessions SessionCutter
	// Revoke is identity's refresh-token revoke (SessionRevoker, H1), called once per removal mark after its cut is
	// written; newKeysModule fails when nil. Nil here revokes nothing (unit rigs), like Push.
	Revoke SessionRevoker
	// RevokeCap is the per-uid daily backstop on Revoke (KEYS_SESSION_REVOKES_PER_DAY, default 50; H1 review L6), keyed by
	// the uid. Nil turns the backstop off: KEYS_SESSION_REVOKES_PER_DAY=0, and unit rigs. The per-(uid, cut) cap
	// (RevokesPerCutPerDay) is not configurable and always applies. A revoke must pass both; over either the removal still
	// succeeds and the cut is still written, only the Admin call is skipped (revokeSessions).
	RevokeCap *ratelimit.DailyCap
	// Push is notifications' push registrations (PushRegistrations), dropped when a REMOTE removal carries a session cut;
	// newKeysModule fails when nil. Nil here drops nothing (unit rigs).
	Push PushRegistrations
	// Groups takes a removed device out of the caller's encrypted groups before the device is deleted (GroupDevices);
	// newKeysModule fails when nil. Nil here removes from no group (unit rigs).
	Groups GroupDevices
	// SignInTrust checks whether the caller's signing method is confirmed in the account's authBaseline before a REMOTE
	// removal marks or cuts; nil skips the check (unit rigs).
	SignInTrust SignInTrust
}

type service struct {
	repo          Repo
	now           func() time.Time
	perm          Permission
	flags         FlagChecker
	claimCaps     ClaimCaps
	chargeLookups func(context.Context, string, int) error
	convID        func(callerUID, targetUID string) string
	log           *slog.Logger
	reauthMaxAge  time.Duration
	sessions      SessionCutter
	revoke        SessionRevoker
	revokeCap     *ratelimit.DailyCap
	cutCap        *ratelimit.DailyCap
	push          PushRegistrations
	groups        GroupDevices
	signInTrust   SignInTrust
}

// New builds the service.
func New(d Deps) Service {
	now := d.Now
	if now == nil {
		now = time.Now
	}
	log := d.Log
	if log == nil {
		log = slog.Default()
	}
	return &service{repo: d.Repo, now: now, perm: d.Permission, flags: d.Flags, claimCaps: d.ClaimCaps, chargeLookups: d.ChargeLookups,
		convID: d.ConversationID, log: log, reauthMaxAge: d.ReauthMaxAge, sessions: d.Sessions, revoke: d.Revoke, revokeCap: d.RevokeCap,
		cutCap: ratelimit.NewDailyCap(RevokesPerCutPerDay).WithClock(now), push: d.Push, groups: d.Groups, signInTrust: d.SignInTrust}
}

var _ Service = (*service)(nil)

func begin(ctx context.Context, op string) { logger.SetRequestField(ctx, fieldOp, op) }

// invalid records the rejection on the request line and returns the VALIDATION error. The value is never echoed.
func invalid(ctx context.Context, field, msg string) error {
	logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+rejectValidation)
	return apierr.Validation(field, msg)
}

func validDeviceID(ctx context.Context, id string) error {
	if !ValidDeviceID(id) {
		return invalid(ctx, "device_id", "device_id must be 16-64 characters of [A-Za-z0-9_-]")
	}
	return nil
}

// fieldStuckRemovals is the request-line count of stuck REMOTE removals a Register finished (a count, never an id).
const fieldStuckRemovals = "stuck_removals_finished"

// Register validates, then publishes or refreshes the device. At the cap, when the repository reports device documents
// carrying removedAt (StuckRemovalsError: REMOTE removals that stopped after their mark), it finishes each of them with
// repo.RemoveRemoving (never a live document; the ids are already marked, so no sign-in is needed and the marks stay)
// and runs the repository's Register
// once more; a second StuckRemovalsError is LIMIT_REACHED, never a loop. Without this, up to MaxDevicesPerUser
// interrupted removals would hold every slot for good, with nothing in ListMyKeyDevices to remove.
func (s *service) Register(ctx context.Context, uid, deviceID string, signatureKey []byte) (Device, error) {
	begin(ctx, "register")
	if err := validDeviceID(ctx, deviceID); err != nil {
		return Device{}, err
	}
	if len(signatureKey) != SignatureKeyBytes {
		return Device{}, invalid(ctx, "signature_public_key", "signature_public_key must be exactly 32 bytes")
	}
	now := s.now()
	in := Device{ID: deviceID, SignatureKey: cloneBytes(signatureKey), CreatedAt: now, LastSeenAt: now}
	if s.flags != nil && s.flags.Enabled(uid, DeviceHoldFlag) {
		in.HeldUntil = now.Add(DeviceHold)
	}
	d, err := s.repo.Register(ctx, uid, in, now)
	var stuck *StuckRemovalsError
	if errors.As(err, &stuck) {
		for _, id := range stuck.DeviceIDs {
			if lerr := s.leaveGroups(ctx, uid, id); lerr != nil {
				return Device{}, lerr
			}
			if rerr := s.repo.RemoveRemoving(ctx, uid, id); rerr != nil {
				return Device{}, s.mapErr(ctx, "register", uid, logger.RedactErr(rerr, id))
			}
		}
		logger.SetRequestField(ctx, fieldStuckRemovals, len(stuck.DeviceIDs))
		d, err = s.repo.Register(ctx, uid, in, now)
	}
	if errors.Is(err, ErrDeviceStamped) {
		// The repository stamped a live document under a mark and committed. Finish that removal now, so its key material
		// does not stay without a deadline. Queue MLS group removals before deleting the device document so peers remove
		// it from groups. The answer is DEVICE_REMOVED either way: a failed finish leaves a stuck removal, which a
		// Register at the cap finishes.
		if lerr := s.leaveGroups(ctx, uid, deviceID); lerr != nil {
			slog.WarnContext(ctx, "keys_stamped_leave_groups_failed", "uid_hash", logger.HashUID(uid),
				"err", logger.RedactErr(lerr, uid, deviceID).Error())
		} else if rerr := s.repo.RemoveRemoving(ctx, uid, deviceID); rerr != nil {
			slog.WarnContext(ctx, "keys_stamped_finish_failed", "uid_hash", logger.HashUID(uid),
				"err", logger.RedactErr(rerr, uid, deviceID).Error())
		}
	}
	if err != nil {
		return Device{}, s.mapErr(ctx, "register", uid, err)
	}
	if d.LastSeenAt.Equal(now) {
		logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	} else {
		logger.SetRequestField(ctx, fieldOutcome, outcomeNoop)
	}
	d = cloneDevice(d)
	d.HeldUntil = holdEnds(d, now)
	return d, nil
}

// ListMine answers the caller's devices, oldest first, inactive ones included and marked (Inactive, from the clock).
func (s *service) ListMine(ctx context.Context, uid string) ([]Device, error) {
	begin(ctx, "list")
	ds, err := s.repo.List(ctx, uid)
	if err != nil {
		return nil, s.mapErr(ctx, "list", uid, err)
	}
	now := s.now()
	out := make([]Device, 0, len(ds))
	for _, d := range ds {
		d = cloneDevice(d)
		d.Inactive = !d.Active(now)
		d.HeldUntil = holdEnds(d, now)
		out = append(out, d)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	logger.SetRequestField(ctx, fieldDevices, len(out))
	return out, nil
}

// ListMyPackages names the packages stored for the caller's device, with the time of the read.
func (s *service) ListMyPackages(ctx context.Context, uid, deviceID string) (PackageIDs, time.Time, error) {
	begin(ctx, "list_packages")
	if err := validDeviceID(ctx, deviceID); err != nil {
		return PackageIDs{}, time.Time{}, err
	}
	now := s.now()
	ids, err := s.repo.PackageIDs(ctx, uid, deviceID)
	if err != nil {
		return PackageIDs{}, time.Time{}, s.mapErr(ctx, "list_packages", uid, err)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	return ids, now, nil
}

// Remove validates the id and the reason, then deletes the device; a missing device is success. RemoveRemote marks the id
// first (removal-server design 2026-11-23, 2.3): (1) whether the sign-in is recent (authn.IsRecentSignIn with
// ACCOUNT_DELETE_REAUTH_MAX_AGE; no read); (2) the mark transaction (MarkRemoved), which decides on the documents it reads:
// a retry (a mark, and no device document or one already carrying removedAt) needs no recent sign-in, anything else
// (no mark yet, or a mark over a live document an image without the marks wrote) does, else REAUTH_REQUIRED with nothing
// written; it stamps the device document with removedAt, so every read skips it from here on; (3) the usual sweep and
// delete. A REMOTE removal of an id that was never registered still writes a mark, so the answer tells nothing about
// whether the id existed.
func (s *service) Remove(ctx context.Context, uid, deviceID string, reason RemoveReason) error {
	_, err := s.RemoveDevice(ctx, uid, deviceID, reason)
	return err
}

// fieldSessionsEnded is the request-line field of a REMOTE removal: whether the account's other sessions are cut
// (other_sessions_ended). A bool, never the cut time.
const fieldSessionsEnded = "other_sessions_ended"

// RemoveDevice implements Service. REMOTE, after the reauth decision (see Remove): (3) the mark transaction also records
// the session cut when device_sign_out is on for the caller and the sign-in is recent (cut = the caller's auth_time, so
// the caller's own session passes the cut; a retry without a recent sign-in never asks for one, it only finishes a cut
// already on the mark); (4) a cut on the mark that is not done is written through SessionCutter, then noted done on the
// mark; both before the sweep, so a failure leaves the device for the retry, which needs no sign-in and writes the same
// cut; (4a) with the cut done and the mark's revokeDone not set, the account's Firebase refresh tokens are revoked
// (revokeSessions, H1), then noted done on the mark; a failure is the same retryable UNAVAILABLE before the sweep, and the
// retry revokes again; (4b) with the cut done, the push registrations from before it are dropped (dropPush); a failed drop is a retryable
// UNAVAILABLE before the sweep, so the key device stays for the retry; (5) the sweep and delete.
func (s *service) RemoveDevice(ctx context.Context, uid, deviceID string, reason RemoveReason) (RemoveResult, error) {
	begin(ctx, "remove")
	if err := validDeviceID(ctx, deviceID); err != nil {
		return RemoveResult{}, err
	}
	if reason != RemoveSignOut && reason != RemoveRemote {
		return RemoveResult{}, invalid(ctx, "reason", "reason must be a known RemoveReason")
	}
	logger.SetRequestField(ctx, fieldReason, reason.String())
	var res RemoveResult
	if reason == RemoveRemote {
		if s.signInTrust != nil {
			trusted, err := s.signInTrust.SignInMethodTrusted(ctx)
			if err != nil {
				return RemoveResult{}, s.mapErr(ctx, "remove", uid, err)
			}
			if !trusted {
				logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"sign_in_method_unconfirmed")
				return RemoveResult{}, apierr.New(
					connect.CodeFailedPrecondition,
					commonv1.ErrorReason_ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
					"sign in with a confirmed method to remove a device",
				)
			}
		}
		now := s.now()
		// A zero window is refused here too: authn.IsRecentSignIn with maxAge 0 still accepts an auth_time equal to now.
		maxAge := s.reauthMaxAge
		if maxAge <= 0 {
			maxAge = -time.Hour
		}
		recent := authn.IsRecentSignIn(ctx, maxAge, now)
		var cut time.Time
		if recent && s.flags != nil && s.flags.Enabled(uid, DeviceSignOutFlag) {
			claims, _ := authn.ClaimsFromContext(ctx)
			cut = claims.AuthTime.UTC() // non-zero: IsRecentSignIn refuses a zero auth_time
		}
		st, err := s.repo.MarkRemovedCut(ctx, uid, deviceID, now, recent, cut)
		if errors.Is(err, ErrReauthRequired) {
			logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"reauth_required")
			return RemoveResult{}, reauthRequired(ctx, uid, maxAge, now)
		}
		if err != nil {
			return RemoveResult{}, s.mapErr(ctx, "remove", uid, err)
		}
		if !st.CutAt.IsZero() && !st.CutDone {
			if err := s.cutSessions(ctx, uid, deviceID, st.CutAt); err != nil {
				return RemoveResult{}, err
			}
			st.CutDone = true
		}
		// (4a, H1) with the cut done, the account's refresh tokens are revoked once per mark; a failure stops here.
		if st.CutDone && !st.RevokeDone {
			if err := s.revokeSessions(ctx, uid, deviceID, st.CutAt); err != nil {
				return RemoveResult{}, err
			}
		}
		if st.CutDone {
			if err := s.dropPush(ctx, uid, st.CutAt); err != nil {
				return RemoveResult{}, err
			}
		}
		res.OtherSessionsEnded = st.CutDone
		logger.SetRequestField(ctx, fieldSessionsEnded, res.OtherSessionsEnded)
	} else if err := s.checkWriteProof(ctx, WriteSignOut, uid, deviceID, nil, nil); err != nil {
		// (K-2) A SIGN_OUT removal, with FEATURE_KEYS_SIGNED_WRITES on, needs a device's proof (checkWriteProof).
		return RemoveResult{}, err
	}
	// (5a) Both reasons: the device leaves the caller's encrypted groups (queued for an MLS removal commit) before its
	// keys go, so a failure leaves the device for the retry and a removed device never gets a later epoch's keys.
	if err := s.leaveGroups(ctx, uid, deviceID); err != nil {
		return RemoveResult{}, err
	}
	if err := s.repo.Remove(ctx, uid, deviceID); err != nil {
		return RemoveResult{}, s.mapErr(ctx, "remove", uid, err)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	return res, nil
}

// cutSessions writes the mark's cut on the account and notes it done on the mark. Either failure is a retryable plain
// UNAVAILABLE (removalRetryable; outcome session_cut_failed, a WARN with the uid hashed and the ids redacted): the retry writes the same cut
// again (identity keeps the maximum) and needs no sign-in, the id being marked.
func (s *service) cutSessions(ctx context.Context, uid, deviceID string, at time.Time) error {
	var err error
	if s.sessions == nil {
		err = errors.New("keys: remove: no session cutter wired")
	} else if err = s.sessions.EndSessionsBefore(ctx, uid, at); err == nil {
		err = s.repo.MarkCutDone(ctx, uid, deviceID)
	}
	if err == nil {
		return nil
	}
	logger.SetRequestField(ctx, fieldOutcome, "session_cut_failed")
	slog.WarnContext(ctx, "keys_session_cut_failed", "uid_hash", logger.HashUID(uid),
		"err", logger.RedactErr(err, uid, deviceID).Error())
	return removalRetryable()
}

// fieldSessionsRevoked is the request-line bool of a REMOTE removal's refresh-token revoke (H1): true when it revoked,
// false when it skipped (fieldRevokeSkipped says why). fieldRevokeSkipped is a fixed reason, never a uid or a time.
const (
	fieldSessionsRevoked = "sessions_revoked"
	fieldRevokeSkipped   = "sessions_revoke_skipped"
	revokeSkippedNoCut   = "no_cut"
	revokeSkippedCapped  = "capped"
)

// The fields of keys_session_revoke_capped that put it in identity's C3 auth_admin_op family (auth_admin_op
// revoke_sessions, account_job session_cut, actor caller), so one log-based metric on auth_admin_op="revoke_sessions"
// counts the revokes made (identity's NOTICE lines) and the ones skipped here (outcome capped). Identity's audit
// constants are checked against these by apiserver's TestKeysRevokeCappedLogMatchesIdentityAudit (keys never imports
// identity), and the full line shape is pinned by TestRemoveDevice_RevokeCap.
const (
	authAdminOpRevokeSessions = "revoke_sessions"
	authAdminJobSessionCut    = "session_cut"
	authAdminActorCaller      = "caller"
	authAdminOutcomeCapped    = "capped"
	revokeCapCut              = "cut"
	revokeCapUID              = "uid"
)

// The fixed stages of keys_session_revoke_failed (never the error text: an Auth SDK error may quote the response).
const (
	revokeStageRevoke = "revoke"
	revokeStageMark   = "mark"
)

// revokeRetryBudget is the time a failed revoke needs left on the request deadline (rpcDeadline, 8 s) for its one inline
// retry: identity's Auth call has a 3 s timeout, and the push drop (3 s) and the sweep still follow.
const revokeRetryBudget = 4 * time.Second

// revokeOnce calls the revoke with one inline retry (security review M2) when the first attempt failed with a retryable
// error and the request still has revokeRetryBudget left. ErrNoCutToRevoke and ErrRevokeRefused are never retried.
func (s *service) revokeOnce(ctx context.Context, uid string, cut time.Time) error {
	err := s.revoke.RevokeSessionsAt(ctx, uid, cut)
	if err == nil || errors.Is(err, ErrNoCutToRevoke) || errors.Is(err, ErrRevokeRefused) || ctx.Err() != nil {
		return err
	}
	if d, ok := ctx.Deadline(); ok && time.Until(d) < revokeRetryBudget {
		return err
	}
	return s.revoke.RevokeSessionsAt(ctx, uid, cut)
}

// revokeSessions revokes the account's Firebase refresh tokens for the mark's cut (security audit H1) and notes it done
// on the mark (revokeDone). Cut first, then revoke: identity's C1 check needs the cut on the account, and the cut is what
// ends the thief's ID tokens at our API while they stay valid (up to 1 h). The revoke stops the thief's refresh token from
// minting new ID tokens, so it cannot link a sign-in method through Identity Toolkit and sign in past the cut. It also
// signs out the remover's own other sessions and, at its next token refresh, the remover's current one (it must sign in
// again; the cut is the remover's auth_time, so the new sign-in passes it). It runs once per mark: a retry after a done
// revoke does not revoke again; a retry after a failed revoke or a failed note does (revoking twice only moves Firebase's
// validSince forward). A failed revoke is retried once inline (revokeOnce). A failure after that is a WARN with the uid
// hashed and a fixed stage, and the plain retryable UNAVAILABLE before the sweep (removalRetryable). ErrNoCutToRevoke
// (the cut was cleared by an operator, or the profile is gone) skips the revoke: sessions_revoked=false with the fixed
// reason no_cut, a WARN, nothing noted on the mark (a later retry asks again, and skips again), and the removal goes on
// to the push drop and the sweep. Nil revoke (unit rigs) does nothing; newKeysModule requires it.
//
// Two IST-day caps apply here (H1 review L6, fix round 2): a fixed per-(uid, cut) cap (cutCap, RevokesPerCutPerDay = 3,
// always on) and an optional per-uid backstop (revokeCap, KEYS_SESSION_REVOKES_PER_DAY, default 50, 0 = off). Only a mark
// whose cut is done and whose revoke is not (one revoke per mark) reaches this: a retry of an already-revoked mark spends
// nothing. A revoke must pass both caps (units are taken up front so concurrent removals cannot pass either cap; if
// cutCap passes and revokeCap denies, cutCap is rolled back so no unit leaks). Only a successful revoke counts: both caps
// are refunded when revokeOnce, inline retry included, returns any error (no cut to revoke for, a C1 refusal, or a failed
// Admin call). A revoke that succeeded keeps both units even when the revokeDone note then fails (the Admin call did
// revoke). Over either cap the Admin call is skipped, sessions_revoked=false with the fixed reason capped, and exactly
// one WARN keys_session_revoke_capped is logged (uid_hash, the auth_admin_op family fields, and cap="cut"|"uid"). The
// removal then finishes and sweeps the device, so the client never replays it: the session cut is written and guards our
// API (other_sessions_ended stays true), while pre-cut refresh tokens stay valid at Firebase (e.g. can reach Identity
// Toolkit) until an operator runs the manual revoke follow-up triggered by the alert.
func (s *service) revokeSessions(ctx context.Context, uid, deviceID string, cut time.Time) error {
	if s.revoke == nil {
		return nil
	}
	cutKey := revokeCutCapKey(uid, cut)
	if s.cutCap != nil && !s.cutCap.Allow(cutKey) {
		s.logRevokeCapped(ctx, uid, revokeCapCut)
		return nil
	}
	if s.revokeCap != nil && !s.revokeCap.Allow(uid) {
		if s.cutCap != nil {
			s.cutCap.Refund(cutKey, 1)
		}
		s.logRevokeCapped(ctx, uid, revokeCapUID)
		return nil
	}
	stage := revokeStageRevoke
	err := s.revokeOnce(ctx, uid, cut)
	// A failed revoke refunds both caps (controller rulings 2026-11-27 Fix 1 and Fix 2). Why: if failed Admin calls
	// counted, a client retrying a stuck removal through a Firebase Auth outage would use up the cap, and the removal
	// would then finish capped, with pre-cut refresh tokens still valid at Firebase. Security beats the cost of rare
	// failed calls, which stay bounded by RATE_LIMIT_KEYS_WRITE_PER_MIN and the inline-retry budget.
	// Sibling race (R3): if two concurrent removals arrive at the last unit, the first takes it and fails at Admin
	// (refunding it), while the second arrives mid-flight, sees the cap full, and finishes capped (no refund on the capped
	// path — it took no unit). That capped sibling is still covered when the failed call is retried after the outage: the
	// retry revokes all refresh tokens issued before now, invalidating the same pre-cut tokens.
	if err != nil {
		if s.cutCap != nil {
			s.cutCap.Refund(cutKey, 1)
		}
		if s.revokeCap != nil {
			s.revokeCap.Refund(uid, 1)
		}
	}
	if errors.Is(err, ErrNoCutToRevoke) {
		logger.SetRequestField(ctx, fieldSessionsRevoked, false)
		logger.SetRequestField(ctx, fieldRevokeSkipped, revokeSkippedNoCut)
		s.log.WarnContext(ctx, "keys_session_revoke_skipped", "uid_hash", logger.HashUID(uid), "reason", revokeSkippedNoCut)
		return nil
	}
	if err == nil {
		stage = revokeStageMark
		err = s.repo.MarkRevokeDone(ctx, uid, deviceID)
	}
	if err == nil {
		logger.SetRequestField(ctx, fieldSessionsRevoked, true)
		return nil
	}
	logger.SetRequestField(ctx, fieldOutcome, "session_revoke_failed")
	s.log.WarnContext(ctx, "keys_session_revoke_failed", "uid_hash", logger.HashUID(uid), "stage", stage,
		"grpc_code", grpcCode(err).String())
	return removalRetryable()
}

func (s *service) logRevokeCapped(ctx context.Context, uid, capKind string) {
	logger.SetRequestField(ctx, fieldSessionsRevoked, false)
	logger.SetRequestField(ctx, fieldRevokeSkipped, revokeSkippedCapped)
	s.log.WarnContext(ctx, "keys_session_revoke_capped", "uid_hash", logger.HashUID(uid),
		"auth_admin_op", authAdminOpRevokeSessions, "outcome", authAdminOutcomeCapped,
		"account_job", authAdminJobSessionCut, "actor", authAdminActorCaller,
		"cap", capKind)
}

// revokeCutCapKey is the per-(uid, cut) cap's key: the first 32 hex characters of the SHA-256 of "uid|<cut unix nanos>",
// normalized to UTC so timezone/monotonic differences never split a cut, and holding no raw uid.
func revokeCutCapKey(uid string, cut time.Time) string {
	sum := sha256.Sum256([]byte(fmt.Sprintf("%s|%d", uid, cut.UTC().UnixNano())))
	return hex.EncodeToString(sum[:16])
}

// removalRetryable is the answer of a REMOTE removal that stopped after its mark (a failed session cut, revoke or push drop):
// a plain UNAVAILABLE with no ErrorDetail and no retry_after (lane D PR 5 fix round 1, items 5 and 10). The shape is
// what makes the app retry: its connect_error_mapper maps UNAVAILABLE with an ErrorDetail and a retry_after to
// ScreeningUnavailableException, which the removal queue's _definiteRefusal treats as a refusal and settles from the own
// list (no longer showing the stamped device: "removed", never resent); a plain UNAVAILABLE maps to NetworkException, so
// the stored intent stays and the next pass sends it again. The retry needs no sign-in (the id is marked) and finishes the
// cut, the drop and the sweep.
// fieldGroupsLeft is the request-line count of encrypted groups a removal took the device out of; fieldGroupsLeaveFailed
// is set when that failed. Counts and bools only.
const (
	fieldGroupsLeft        = "groups_left"
	fieldGroupsLeaveFailed = "groups_leave_failed"
)

// leaveGroups takes deviceID out of uid's encrypted groups (GroupDevices). A failure is a retryable UNAVAILABLE before
// the delete; the retry runs it again (idempotent).
func (s *service) leaveGroups(ctx context.Context, uid, deviceID string) error {
	if s.groups == nil {
		return nil
	}
	n, err := s.groups.RemoveGroupDevice(ctx, uid, deviceID)
	if err == nil {
		logger.SetRequestField(ctx, fieldGroupsLeft, n)
		return nil
	}
	logger.SetRequestField(ctx, fieldGroupsLeaveFailed, true)
	logger.SetRequestField(ctx, fieldOutcome, "groups_leave_failed")
	s.log.WarnContext(ctx, "keys_groups_leave_failed", "grpc_code", grpcCode(err).String())
	return removalRetryable()
}

func removalRetryable() error {
	return connect.NewError(connect.CodeUnavailable, errors.New("temporarily busy, please retry"))
}

// fieldPushDropped is the request-line count of push registrations a REMOTE removal with a session cut deleted;
// fieldPushDropFailed is set when that drop failed. Counts and bools only, never a uid, a time or a token.
const (
	fieldPushDropped    = "push_registrations_dropped"
	fieldPushDropFailed = "push_drop_failed"
)

// pushDropTimeout bounds the drop inside the RPC deadline (rpcDeadline), derived from the request context, so a slow
// notifications store cannot use up the time the sweep needs (fix round 1, security L4).
const pushDropTimeout = 3 * time.Second

// The fixed reasons of keys_push_drop_failed besides the PushDropReasoner words.
const (
	pushDropReasonDeadline = "deadline"
	pushDropReasonUnknown  = "unknown"
)

// dropPush deletes the push registrations of the account's sign-ins before cut (removal-server design Q9, lane D PR 5), so
// the lost phone stops receiving notifications; honest devices register again after their next sign-in. It runs on every
// REMOTE call whose mark carries a done cut, so the first removal drops them and a retry of the same removal tries again
// (the drop is idempotent). It is gated like the cut write: a cut is only recorded with device_sign_out on for the
// remover.
//
// A failure fails the removal (fix round 1, security M2, overriding the brief's best effort): otherwise nothing would ever
// retry and the lost phone would keep receiving pushes. The answer is a plain UNAVAILABLE, before the sweep, so the key
// device stays and the client's removal queue sends its stored intent again: the cut is already recorded (the thief is
// out) and the id is marked, so the retry needs no sign-in. Plain, without an ErrorDetail or retry_after, on purpose: the
// app maps UNAVAILABLE with a detail and a retry_after to ScreeningUnavailableException, which its removal queue treats as a
// definite refusal and settles from the own list (which no longer shows the stamped device), so it would never resend; a
// plain UNAVAILABLE maps to NetworkException, which keeps the intent for the next pass. The WARN carries a fixed reason
// and the gRPC code, never the error text, a uid, a time or a token.
func (s *service) dropPush(ctx context.Context, uid string, cut time.Time) error {
	if s.push == nil {
		return nil
	}
	dctx, cancel := context.WithTimeout(ctx, pushDropTimeout)
	defer cancel()
	n, err := s.push.DropPushRegistrationsBefore(dctx, uid, cut)
	if err == nil {
		logger.SetRequestField(ctx, fieldPushDropped, n)
		return nil
	}
	reason := pushDropReasonUnknown
	var r PushDropReasoner
	switch {
	case errors.Is(err, context.DeadlineExceeded) || errors.Is(dctx.Err(), context.DeadlineExceeded):
		reason = pushDropReasonDeadline
	case errors.As(err, &r):
		reason = r.PushDropReason()
	}
	logger.SetRequestField(ctx, fieldPushDropFailed, true)
	logger.SetRequestField(ctx, fieldOutcome, "push_drop_failed")
	s.log.WarnContext(ctx, "keys_push_drop_failed", "reason", reason, "grpc_code", grpcCode(err).String())
	return removalRetryable()
}

// grpcCode is the gRPC code anywhere in err's chain (a Firestore error wrapped by notifications), else Unknown.
func grpcCode(err error) codes.Code {
	var gs interface{ GRPCStatus() *status.Status }
	if errors.As(err, &gs) {
		return gs.GRPCStatus().Code()
	}
	return codes.Unknown
}

// fieldReauthRequired is the request-line field authn.RequireRecentSignIn sets on its refusal.
const fieldReauthRequired = "reauth_required"

// reauthRequired answers a MarkRemoved that refused (ErrReauthRequired) with authn.RequireRecentSignIn's own answer (its
// REAUTH_REQUIRED and its reauth_required=true on the request line): the sign-in that decided the refusal was not
// recent, so the same inputs refuse again. Should the two ever disagree (RequireRecentSignIn returns nil), there is no
// refusal to report: the answer is an internal error wrapping ErrReauthRequired (Minor 4: never a fabricated
// REAUTH_REQUIRED), with reauth_required still set on the request line.
func reauthRequired(ctx context.Context, uid string, maxAge time.Duration, now time.Time) error {
	if err := authn.RequireRecentSignIn(ctx, maxAge, now); err != nil {
		return err
	}
	logger.SetRequestField(ctx, fieldReauthRequired, true)
	return logger.RedactErr(fmt.Errorf("keys: remove: the mark transaction refused a sign-in authn finds recent: %w", ErrReauthRequired), uid)
}

// Upload validates, deduplicates the packages by bytes (first occurrence wins, order kept) and hands copies to the repo.
func (s *service) Upload(ctx context.Context, uid, deviceID string, packages [][]byte, lastResort []byte) (int, bool, error) {
	begin(ctx, "upload")
	if err := validDeviceID(ctx, deviceID); err != nil {
		return 0, false, err
	}
	if len(packages) > MaxUploadBatch {
		return 0, false, invalid(ctx, "key_packages", "at most 100 key packages per upload")
	}
	for _, p := range packages {
		if len(p) < 1 || len(p) > MaxKeyPackageBytes {
			return 0, false, invalid(ctx, "key_packages", "each key package must be 1-4096 bytes")
		}
	}
	if len(lastResort) > MaxKeyPackageBytes {
		return 0, false, invalid(ctx, "last_resort_key_package", "last_resort_key_package must be 1-4096 bytes")
	}
	// proto3 cannot tell an empty bytes field from an absent one, so empty means "no last-resort package".
	var lr []byte
	if len(lastResort) > 0 {
		lr = cloneBytes(lastResort)
	}
	if len(packages) == 0 && lr == nil {
		return 0, false, invalid(ctx, "key_packages", "send key_packages or last_resort_key_package")
	}
	if err := s.checkWriteProof(ctx, WriteUpload, uid, deviceID, packages, lastResort); err != nil {
		return 0, false, err
	}
	uniq := dedupe(packages)
	logger.SetRequestField(ctx, fieldPackages, len(uniq))
	n, has, err := s.repo.Upload(ctx, uid, deviceID, uniq, lr, s.now())
	if err != nil {
		return 0, false, s.mapErr(ctx, "upload", uid, err)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	logger.SetRequestField(ctx, fieldPoolCount, n)
	logger.SetRequestField(ctx, fieldLastResort, has)
	return n, has, nil
}

// cannotMessageText is the one text of every CANNOT_MESSAGE answer (the same words as messaging's).
const cannotMessageText = "you can't message this account"

// cannotMessage is the single refusal of GetDevices and Claim for every cause: built here only, fresh on each call (so
// no caller can mutate a shared value), with no metadata, cause or retry hint, so its wire form is byte-identical.
func cannotMessage(ctx context.Context) error {
	logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"cannot_message")
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE, cannotMessageText)
}

// permit asks the messaging rules whether uid may message target. As far as the wire is concerned the seam's answer is
// one of three things: nil (allowed); a refusal (ErrCannotMessage, or any *apierr.Error with reason CANNOT_MESSAGE,
// whatever its message or metadata), which becomes the one cannotMessage value; or a failure to decide, which is sealed
// so nothing of the seam's error reaches the client (see sealPermissionErr). No separate existence check: the seam
// refuses an unknown user exactly like a blocked one.
func (s *service) permit(ctx context.Context, op, uid, target string) error {
	if s.perm == nil {
		return cannotMessage(ctx)
	}
	if gid := groupOf(ctx); gid != "" {
		return s.permitGroup(ctx, op, uid, target, gid)
	}
	err := s.perm.CanMessage(ctx, uid, target)
	if err == nil {
		return nil
	}
	var ae *apierr.Error
	if errors.Is(err, ErrCannotMessage) || errors.As(err, &ae) && ae.Reason == commonv1.ErrorReason_ERROR_REASON_CANNOT_MESSAGE {
		return cannotMessage(ctx)
	}
	return s.mapErr(ctx, op, uid, sealPermissionErr(err, uid, target))
}

// sealPermissionErr turns a seam failure into an error that carries nothing the client could see: no *apierr.Error or
// *connect.Error is reachable through it (so its code, reason, message, metadata and retry hint are dropped), only its
// class survives, the way mapErr derives classes for repository errors: contention stays Aborted and a deadline stays
// DeadlineExceeded (both UNAVAILABLE with retry), anything else is an unknown error (INTERNAL). The text, with both uids
// hashed, is kept for the server log.
func sealPermissionErr(err error, uid, target string) error {
	text := logger.RedactErr(fmt.Errorf("keys: permission: %w", err), uid, target).Error()
	switch {
	case store.IsContention(err):
		return status.Error(codes.Aborted, text)
	case errors.Is(err, context.DeadlineExceeded) || status.Code(err) == codes.DeadlineExceeded:
		return status.Error(codes.DeadlineExceeded, text)
	}
	return errors.New(text)
}

// targetOn reports whether the flag is on for target (a nil checker is off).
func (s *service) targetOn(target string) bool {
	return s.flags != nil && s.flags.Enabled(target, FlagName)
}

// GetDevices, in this order: (1) validates the ids; (2) checks permission for every other user in request order (before
// any flag check, shared-conversation check or read); (3) asks Permission.SharesEncryptedConversation for every other user
// in request order (a failure is an error before any device read; a nil Permission is "not shared"); (4) reads devices
// concurrently, at most MaxLookupUsers queries of at most MaxDevicesPerUser documents each: the caller's own active
// devices when the caller's flag is on; for another user every registered device (List) when the pair shares an
// accepted encrypted conversation (a pending message request does not count), else the active devices (ActiveDevices)
// when the flag is on for both, else nothing; (5) strips another user's device to id, key and the Inactive marker.
func (s *service) GetDevices(ctx context.Context, uid string, userIDs []string) (map[string][]Device, error) {
	begin(ctx, "get_devices")
	if len(userIDs) < 1 || len(userIDs) > MaxLookupUsers {
		return nil, invalid(ctx, "user_ids", "send 1-10 user_ids")
	}
	seen := make(map[string]bool, len(userIDs))
	for _, id := range userIDs {
		if !ids.ValidUID(id) {
			return nil, invalid(ctx, "user_ids", ids.UIDMessage)
		}
		if seen[id] {
			return nil, invalid(ctx, "user_ids", "user_ids must be distinct")
		}
		seen[id] = true
	}
	logger.SetRequestField(ctx, fieldUsers, len(userIDs))
	if s.chargeLookups != nil {
		if err := s.chargeLookups(ctx, uid, len(userIDs)); err != nil {
			logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"rate_limited")
			return nil, err
		}
	}
	for _, id := range userIDs {
		if id != uid {
			if err := s.permit(ctx, "get_devices", uid, id); err != nil {
				return nil, err
			}
		}
	}
	callerOn := s.targetOn(uid)
	shared := make([]bool, len(userIDs))
	if s.perm != nil {
		sg, sctx := errgroup.WithContext(ctx)
		sg.SetLimit(lookupFanout)
		for i, id := range userIDs {
			if id == uid {
				continue
			}
			sg.Go(mw.RecoverGo(ctx, s.log, "keys/shares_worker", func() error {
				ok, err := s.perm.SharesEncryptedConversation(sctx, uid, id)
				if err != nil {
					return sealPermissionErr(err, uid, id)
				}
				shared[i] = ok
				return nil
			}))
		}
		if err := sg.Wait(); err != nil {
			return nil, s.mapErr(ctx, "get_devices", uid, err)
		}
	}
	now := s.now()
	found := make([][]Device, len(userIDs))
	g, gctx := errgroup.WithContext(ctx)
	g.SetLimit(lookupFanout)
	for i, id := range userIDs {
		var read func(context.Context, string, time.Time) ([]Device, error)
		switch {
		case id == uid:
			if callerOn {
				read = s.repo.ActiveDevices
			}
		case shared[i]:
			read = func(ctx context.Context, target string, _ time.Time) ([]Device, error) {
				return s.repo.List(ctx, target)
			}
		case callerOn && s.targetOn(id):
			read = s.repo.ActiveDevices
		}
		if read == nil {
			continue
		}
		g.Go(mw.RecoverGo(ctx, s.log, "keys/lookup_worker", func() error {
			ds, err := read(gctx, id, now)
			if err != nil {
				return logger.RedactErr(err, id)
			}
			found[i] = ds
			return nil
		}))
	}
	if err := g.Wait(); err != nil {
		return nil, s.mapErr(ctx, "get_devices", uid, err)
	}
	out := make(map[string][]Device, len(userIDs))
	total := 0
	for i, id := range userIDs {
		list := make([]Device, 0, len(found[i]))
		for _, d := range found[i] {
			if d.Held(now) {
				continue // the new-device hold: no one encrypts to a held device, a shared pair included
			}
			inactive := !d.Active(now)
			if inactive && !shared[i] {
				continue // the activity filter of the ActiveDevices paths; a shared pair gets every registered device
			}
			d = cloneDevice(d)
			d.Inactive = inactive
			if id != uid {
				// Another user's device: only its id, signature key and the Inactive marker. No counts and no
				// timestamps (the handler sends zero times as absent); Inactive has already used LastSeenAt.
				d.PoolCount, d.HasLastResort = 0, false
				d.CreatedAt, d.LastSeenAt, d.HeldUntil = time.Time{}, time.Time{}, time.Time{}
			}
			list = append(list, d)
		}
		out[id] = list
		total += len(list)
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	logger.SetRequestField(ctx, fieldDevices, total)
	return out, nil
}

var _ DeviceDirectory = (*service)(nil)

// ActiveDeviceIDs implements DeviceDirectory: one ActiveDevices query (Limit MaxDevicesPerUser), filtered again with
// Active(now) like GetDevices, with no permission or flag check and no request-line field.
func (s *service) ActiveDeviceIDs(ctx context.Context, uid string) ([]string, error) {
	now := s.now()
	ds, err := s.repo.ActiveDevices(ctx, uid, now)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("keys: active device ids: %w", err), uid)
	}
	out := make([]string, 0, len(ds))
	for _, d := range ds {
		if d.Usable(now) {
			out = append(out, d.ID)
		}
	}
	return out, nil
}

// DeviceIDs implements DeviceDirectory: one List query (Limit MaxDevicesPerUser), inactive devices included, with no
// permission or flag check and no request-line field.
func (s *service) DeviceIDs(ctx context.Context, uid string) ([]string, error) {
	ds, err := s.repo.List(ctx, uid)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("keys: device ids: %w", err), uid)
	}
	out := make([]string, 0, len(ds))
	for _, d := range ds {
		out = append(out, d.ID)
	}
	return out, nil
}

// Claim validates, draws one unit of the per-(caller, target) daily cap (every well-formed request, the caller's own id
// included), checks permission and the target's flag (another user), then claims through the repository
// (compare-and-delete per device). The excluded device is passed to the repository only for the caller's own id, where it must exist; for another user
// a well-formed exclude_device_id is accepted and not used (it exists for a device claiming its own user's others).
//
// It also returns the id of the (caller, target) conversation (the injected ConversationID) on every nil-error return for
// another user, the flag-off target's empty success included; "" for a self-claim and with every error.
func (s *service) Claim(ctx context.Context, uid, targetUID, excludeDeviceID string) ([]Claimed, string, error) {
	begin(ctx, "claim")
	if !ids.ValidUID(targetUID) {
		return nil, "", invalid(ctx, "user_id", ids.UIDMessage)
	}
	self := targetUID == uid
	if (self || excludeDeviceID != "") && !ValidDeviceID(excludeDeviceID) {
		return nil, "", invalid(ctx, "exclude_device_id", excludeMessage)
	}
	// The per-(caller, target) daily cap: counted for every well-formed request, self included, before the permission
	// check, the target's flag or any read, so a capped answer is the same for a blocked, unknown or real target.
	claimCap := s.claimCaps.of(self)
	if claimCap != nil && !claimCap.AllowCtx(ctx, claimCapKey(uid, targetUID)) {
		logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"rate_limited")
		return nil, "", claimCap.ExceededError(ctx, LimitClaimsPerTargetDaily)
	}
	exclude, convID := "", ""
	if self {
		exclude = excludeDeviceID
	} else {
		if err := s.permit(ctx, "claim", uid, targetUID); err != nil {
			return nil, "", err
		}
		if s.convID != nil && groupOf(ctx) == "" {
			convID = s.convID(uid, targetUID) // a group claim adds a device to the group: no conversation
		}
		if !s.targetOn(targetUID) {
			logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
			logger.SetRequestField(ctx, fieldDevices, 0)
			return []Claimed{}, convID, nil
		}
	}
	got, err := s.repo.Claim(ctx, targetUID, exclude, s.now())
	if errors.Is(err, ErrExcludeNotFound) {
		return nil, "", invalid(ctx, "exclude_device_id", excludeMessage)
	}
	if err != nil {
		return nil, "", s.mapErr(ctx, "claim", uid, logger.RedactErr(err, targetUID))
	}
	out := make([]Claimed, 0, len(got))
	consumed, lastResort, replayed := 0, 0, 0
	for _, c := range got {
		switch {
		case c.Replayed:
			replayed++
		case c.LastResort:
			lastResort++
		case c.HasKeyPackage:
			consumed++
		}
		out = append(out, cloneClaimed(c))
	}
	logger.SetRequestField(ctx, fieldOutcome, outcomeDone)
	logger.SetRequestField(ctx, fieldDevices, len(out))
	logger.SetRequestField(ctx, fieldPackages, consumed)
	logger.SetRequestField(ctx, fieldLRUsed, lastResort)
	if claimCap != nil && replayed > 0 && consumed == 0 {
		claimCap.RefundCtx(ctx, claimCapKey(uid, targetUID), 1) // sent again: the first send was counted
	}
	return out, convID, nil
}

// claimCapKey is the per-target cap's key for the ordered pair (caller, target): the first 32 hex characters of the
// SHA-256 of "caller|target" ('|' is not a uid character, so the pair is unambiguous). Fixed-size, and it names neither
// uid, so the in-memory counter table holds no user id.
func claimCapKey(callerUID, targetUID string) string {
	sum := sha256.Sum256([]byte(callerUID + "|" + targetUID))
	return hex.EncodeToString(sum[:16])
}

// deviceRemovedText is the one text of DEVICE_REMOVED.
const deviceRemovedText = "this device was removed from your account"

// excludeMessage is the VALIDATION text for exclude_device_id (the value is never echoed).
const excludeMessage = "exclude_device_id must be one of your devices"

// dedupe returns copies of the distinct packages in first-seen order. At most MaxUploadBatch, so the scan is bounded.
func dedupe(packages [][]byte) [][]byte {
	out := make([][]byte, 0, len(packages))
	for _, p := range packages {
		dup := false
		for _, q := range out {
			if bytes.Equal(p, q) {
				dup = true
				break
			}
		}
		if !dup {
			out = append(out, cloneBytes(p))
		}
	}
	return out
}

// mapErr turns a repository error into the handler's answer. Sentinels become their API errors; shaped apierrs pass
// through; a client that left is CANCELED / DEADLINE_EXCEEDED; contention is a retryable UNAVAILABLE; anything else is an
// internal error with the uid replaced by its hash. No message carries a device id, key or package.
func (s *service) mapErr(ctx context.Context, op, uid string, err error) error {
	var ae *apierr.Error
	switch {
	case errors.Is(err, ErrDeviceLimit):
		logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"limit_reached")
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "too many encryption devices").
			WithMeta("limit", limitKeyDevices)
	case errors.Is(err, ErrDeviceRemoved):
		// No metadata and no retry hint: the id is refused for at least RemovalMarkTTL; the device sets up again under a
		// new id. The id is never in the error or the log.
		logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"device_removed")
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_DEVICE_REMOVED, deviceRemovedText)
	case errors.Is(err, ErrKeyMismatch):
		return invalid(ctx, "signature_public_key", "this device is already registered with a different key")
	case errors.Is(err, ErrApproverInvalid):
		return invalid(ctx, "approver_device_id", "approver_device_id must be another of your active encryption devices")
	case errors.Is(err, ErrBadApproval):
		return invalid(ctx, "signature", "the approval signature does not verify")
	case errors.Is(err, ErrNotFound):
		logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+"not_found")
		return apierr.New(connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "device not found")
	case errors.As(err, &ae):
		logger.SetRequestField(ctx, fieldOutcome, outcomeRejected+ae.Code.String())
		return err
	}
	switch {
	case errors.Is(ctx.Err(), context.Canceled):
		return apierr.New(connect.CodeCanceled, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "request canceled")
	case errors.Is(ctx.Err(), context.DeadlineExceeded):
		return apierr.New(connect.CodeDeadlineExceeded, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "deadline exceeded")
	case store.IsContention(err) || errors.Is(err, context.DeadlineExceeded) || status.Code(err) == codes.DeadlineExceeded:
		logger.SetRequestField(ctx, fieldOutcome, "contention")
		slog.WarnContext(ctx, "keys_contention", fieldOp, op, "uid_hash", logger.HashUID(uid))
		return apierr.New(connect.CodeUnavailable, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "temporarily busy, please retry").
			WithRetryAfter(time.Second)
	}
	return logger.RedactErr(fmt.Errorf("keys: %s: %w", op, err), uid)
}
