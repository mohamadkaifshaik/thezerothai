package graph

import (
	"context"
	"errors"
	"log/slog"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

func (s *service) checkFlag(callerUID string) error {
	if !s.flags.Enabled(callerUID, graphFlagName) {
		return flags.DisabledError()
	}
	return nil
}

// Follow. Validation order: flag -> idempotency key format -> target id format -> self ->
// repo transaction (target missing or not ACTIVE, blocked-by, blocks, already following, then the protected-target
// request path or the edge path; see repo_firestore.go's Follow doc comment for that precedence). The target's users doc
// is read inside the transaction, so only the caller's profile goes through identity.Directory (cache-first).
//
// The transaction reads the target users doc and the caller graph (plus the target graph for an overflowed
// caller); the caller's profile comes from the cache the account-status interceptor fills. It writes an edge (follows
// doc, caller graph, 2 counters) or, for a protected target, a request (followRequests Create, caller
// `requested`), and deletes a leftover request to a now-public target (AQ4); a replay (already following,
// or already requested) writes nothing.
// A request returns FOLLOW_STATE_REQUESTED; FEATURE_PRIVATE_ACCOUNTS never gates it.
func (s *service) Follow(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "follow")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{}, selfActionErr("user_id")
	}

	now := s.now()
	// The D6 contention signal: the target's users doc is in every Follow's read set, so a hot target shows as
	// txn_attempts > 1 or UNAVAILABLE here. The hash identifies the target without naming it.
	logger.SetRequestField(ctx, fieldTargetHash, logger.HashUID(targetUID))

	rel, outcome, err := s.repo.Follow(ctx, callerUID, targetUID, now)
	if err != nil {
		return Relationship{}, s.mapFollowErr(callerUID, targetUID, err)
	}
	setOutcome(ctx, outcome)
	requested := rel.FollowState == FollowStateRequested
	switch {
	case outcome == OutcomeReplay:
		logger.SetRequestField(ctx, fieldFollowOutcome, "replay")
	case requested:
		logger.SetRequestField(ctx, fieldFollowOutcome, "requested")
	default:
		logger.SetRequestField(ctx, fieldFollowOutcome, "edge")
	}
	// The caller now follows the target (or already did, on a replay): the target's cached "does the caller follow
	// me" answer on this instance is stale. The caller's own view of the opposite edge is untouched.
	s.cache.ForgetEdge(callerUID, targetUID)
	if outcome == OutcomeCreated {
		s.cache.Invalidate(callerUID)
		if requested {
			// A request changes no counter and creates no edge: no directory Forget, no Followed, one FollowRequested.
			s.events.FollowRequested(ctx, callerUID, targetUID, now)
		} else {
			s.directory.Forget(callerUID, targetUID)
			s.events.Followed(ctx, callerUID, targetUID, now)
		}
		// The followed (or requested) user leaves this viewer's cached suggestions at once.
		s.dropSuggested(callerUID, targetUID)
	}
	return rel, nil
}

func (s *service) mapFollowErr(callerUID, targetUID string, err error) error {
	switch {
	case errors.Is(err, ErrNotFoundOrBlocked):
		return notFoundErr()
	case errors.Is(err, ErrCallerBlocksTarget):
		return targetBlockedErr()
	}
	var lim *LimitReachedError
	if errors.As(err, &lim) {
		return limitReachedErr(lim.Limit)
	}
	return s.internalErr("follow", err, callerUID, targetUID)
}

// Unfollow: two blind batches, idempotent. The edge batch runs first; on its failed
// precondition the withdraw batch deletes a pending follow request (WithdrawRequest). Both failing is NONE with 0
// writes (not following, nothing requested, or a replayed/racing Unfollow). Undo is never gated: withdrawing needs no
// FEATURE_PRIVATE_ACCOUNTS, only the module flag every graph RPC checks. The edge batch is preceded by one read of the edge
// (its age picks how the creator stats count the exit); the withdraw batch is blind. An edge removal updates the graph
// docs and counters, deletes the follows doc and counts one exit of the pair toward the follow_churn cap; a withdraw
// updates the caller's `requested`, deletes the request and counts the same exit; a no-op writes nothing.
func (s *service) Unfollow(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "unfollow")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{UserID: targetUID, FollowState: FollowStateNone}, nil
	}

	now := s.now()
	changed, err := s.repo.Unfollow(ctx, callerUID, targetUID, now)
	if err != nil {
		return Relationship{}, s.internalErr("unfollow", err, callerUID, targetUID)
	}
	withdrawn := false
	if !changed {
		withdrawn, err = s.repo.WithdrawRequest(ctx, callerUID, targetUID, now)
		if err != nil {
			return Relationship{}, s.internalErr("unfollow", err, callerUID, targetUID)
		}
		if withdrawn {
			logger.SetRequestField(ctx, fieldWithdraw, "request")
		} else {
			logger.SetRequestField(ctx, fieldWithdraw, "none")
		}
	}
	if !changed && !withdrawn {
		// Nothing to undo by the edge or request docs. If the caller's (cached) graph still lists the target as followed
		// or requested, the array drifted from its doc (invariant #1 / I-R) and the user would be stuck seeing
		// FOLLOWING or REQUESTED forever: heal it in a transaction that re-reads both. Costs nothing in the normal case.
		snap, err := s.Snapshot(ctx, callerUID)
		if err == nil && (snap.isFollowing(targetUID) || snap.Requested[targetUID]) {
			healed, err := s.repo.HealOutgoing(ctx, callerUID, targetUID, now)
			if err != nil {
				return Relationship{}, s.internalErr("unfollow", err, callerUID, targetUID)
			}
			if healed {
				logger.SetRequestField(ctx, fieldDriftHealed, true)
				withdrawn = true // the caller's graph changed: invalidate it below
			}
		}
	}
	setChanged(ctx, changed || withdrawn)
	// The caller's edge to the target is gone (or never was, on a no-op): drop the target's cached answer for it.
	s.cache.ForgetEdge(callerUID, targetUID)
	if changed || withdrawn {
		s.cache.Invalidate(callerUID)
	}
	if changed {
		s.directory.Forget(callerUID, targetUID) // counters moved; a withdraw moves none
	}
	return Relationship{UserID: targetUID, FollowState: FollowStateNone}, nil
}

// Block. It deletes the follow edges in both directions, plus at most 2 pending follow requests in either direction
// (so at most 4 deletes), without extra reads or writes.
func (s *service) Block(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "block")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{}, selfActionErr("user_id")
	}

	result, err := s.repo.Block(ctx, callerUID, targetUID, s.now())
	if err != nil {
		switch {
		case errors.Is(err, ErrNotFoundOrBlocked):
			return Relationship{}, notFoundErr()
		}
		var lim *LimitReachedError
		if errors.As(err, &lim) {
			return Relationship{}, limitReachedErr(lim.Limit)
		}
		return Relationship{}, s.internalErr("block", err, callerUID, targetUID)
	}
	setOutcome(ctx, result.Outcome)
	logger.SetRequestField(ctx, fieldEdgesGone, b2i(result.CallerWasFollowing)+b2i(result.TargetWasFollowing))
	if result.DriftHealed {
		logger.SetRequestField(ctx, fieldDriftHealed, true)
	}
	logger.SetRequestField(ctx, fieldRequestsGone, result.RequestsGone)
	// A Block deletes both follow edges: drop the cached answer for each direction.
	s.cache.ForgetEdge(callerUID, targetUID)
	s.cache.ForgetEdge(targetUID, callerUID)
	if result.Outcome == OutcomeCreated {
		s.cache.Invalidate(callerUID)
		s.cache.Invalidate(targetUID)
		s.directory.Forget(callerUID, targetUID)
		// Neither side may be suggested to the other from this instance's cache any more.
		s.dropSuggested(callerUID, targetUID)
		s.dropSuggested(targetUID, callerUID)
		if result.BlockedByOverflowHit {
			// Logged here (post-commit), not inside the retryable transaction, so a transaction retry never
			// double-logs (the line is "ERROR blockedby_cap_reached").
			slog.Default().Error("blockedby_cap_reached", "target_uid_hash", logger.HashUID(targetUID))
		}
	}
	return result.Relationship, nil
}

// Unblock. A no-op writes nothing.
func (s *service) Unblock(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "unblock")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{UserID: targetUID, FollowState: FollowStateNone}, nil
	}

	rel, changed, err := s.repo.Unblock(ctx, callerUID, targetUID, s.now())
	if err != nil {
		return Relationship{}, s.internalErr("unblock", err, callerUID, targetUID)
	}
	setChanged(ctx, changed)
	if changed {
		s.cache.Invalidate(callerUID)
		s.cache.Invalidate(targetUID)
		s.directory.Forget(callerUID, targetUID)
	}
	return rel, nil
}

// Mute. It reads the caller graph and the target graph (existence); a replay writes nothing.
// A target without a graph doc => NOT_FOUND, nothing written (same rule as Block; no blockedBy branching).
func (s *service) Mute(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "mute")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{}, selfActionErr("user_id")
	}

	rel, outcome, err := s.repo.Mute(ctx, callerUID, targetUID, s.now())
	if err != nil {
		if errors.Is(err, ErrNotFoundOrBlocked) {
			return Relationship{}, notFoundErr()
		}
		var lim *LimitReachedError
		if errors.As(err, &lim) {
			return Relationship{}, limitReachedErr(lim.Limit)
		}
		return Relationship{}, s.internalErr("mute", err, callerUID, targetUID)
	}
	setOutcome(ctx, outcome)
	if outcome == OutcomeCreated {
		s.cache.Invalidate(callerUID)
		s.dropSuggested(callerUID, targetUID) // A muted user is never suggested
	}
	return rel, nil
}

// Unmute. A no-op writes nothing.
func (s *service) Unmute(ctx context.Context, callerUID, idempotencyKey, targetUID string) (_ Relationship, err error) {
	defer begin(ctx, "unmute")(&err)
	if err := s.checkFlag(callerUID); err != nil {
		return Relationship{}, err
	}
	if idempotencyKeyIssue(idempotencyKey) {
		return Relationship{}, apierr.Validation("idempotency_key", "idempotency_key must be 16-64 chars of [A-Za-z0-9_-]")
	}
	if targetUserIDIssue(targetUID) {
		return Relationship{}, apierr.Validation("user_id", ids.UIDMessage)
	}
	if callerUID == targetUID {
		return Relationship{UserID: targetUID, FollowState: FollowStateNone}, nil
	}

	rel, changed, err := s.repo.Unmute(ctx, callerUID, targetUID, s.now())
	if err != nil {
		return Relationship{}, s.internalErr("unmute", err, callerUID, targetUID)
	}
	setChanged(ctx, changed)
	if changed {
		s.cache.Invalidate(callerUID)
	}
	return rel, nil
}
