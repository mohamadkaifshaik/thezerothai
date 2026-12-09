package graph

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// BlockResult is Block's outcome, including whether the target's blockedBy overflowed at the cap
// — service.go logs that once, after a successful commit (never inside the retryable transaction).
type BlockResult struct {
	Relationship         Relationship
	Outcome              MutationOutcome
	CallerWasFollowing   bool // caller -> target edge existed and was removed
	TargetWasFollowing   bool // target -> caller edge existed and was removed
	BlockedByOverflowHit bool
	RequestsGone         int // pending follow requests deleted: caller -> target and target -> caller, 0 to 2
}

// Block runs the whole Block transaction. It always reads the caller graph and the target graph
// (the target graph doubles as the "unknown user" existence check), plus the follows doc of each edge it removes (at most
// 2 reads; an edge's age decides how the creator stats count the exit, followerExit). A real block writes the caller graph,
// the target graph, plus up to 2 combined-per-doc counter updates, and deletes up to 2 follows docs (mutual
// follow). The caller's own exit also counts toward the pair's follow-churn cap (one more write). A pending
// follow request in either direction (target in the caller's `requested`, caller in the target's) is deleted too, with
// a plain Delete (no Exists: drift cannot fail a Block) and its array entry removed in the graph writes already made: no
// extra reads or writes beyond those, at most 2 extra deletes (so at most 4 deletes with a mutual follow).
func (r *FirestoreRepo) Block(ctx context.Context, callerUID, targetUID string, now time.Time) (BlockResult, error) {
	var result BlockResult
	err := r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {

		callerDoc, _, err := r.getGraphTx(ctx, tx, callerUID)
		if err != nil {
			return err
		}
		targetDoc, targetExists, err := r.getGraphTxExists(ctx, tx, targetUID)
		if err != nil {
			return err
		}
		if !targetExists {
			return ErrNotFoundOrBlocked
		}

		if callerDoc.hasBlocked(targetUID) {
			result = BlockResult{
				Outcome:      OutcomeReplay,
				Relationship: Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Blocking: true, Muting: callerDoc.hasMuted(targetUID)},
			}
			return nil
		}
		if len(callerDoc.Blocked) >= maxBlocked {
			return &LimitReachedError{Limit: "blocked"}
		}

		b := store.NewFirestoreTxBatch(tx)

		callerWasFollowing := callerDoc.hasFollowing(targetUID) // caller -> target edge
		targetWasFollowing := targetDoc.hasFollowing(callerUID) // target -> caller edge
		blockedByOverflow := len(targetDoc.BlockedBy) >= maxBlockedBy

		callerRequested := callerDoc.hasRequested(targetUID) // caller -> target request
		targetRequested := targetDoc.hasRequested(callerUID) // target -> caller request

		// The removed edges' ages decide how each side's creator stats count the lost follower (followerExit). Read
		// here, before the first write of the transaction. An absent edge (drift) reads as of unknown age: a loss.
		var callerEdge, targetEdge followDoc
		if callerWasFollowing {
			ref, err := r.followRef(callerUID, targetUID)
			if err != nil {
				return err
			}
			if callerEdge, _, err = readEdgeTx(tx, ref); err != nil {
				return err
			}
		}
		if targetWasFollowing {
			ref, err := r.followRef(targetUID, callerUID)
			if err != nil {
				return err
			}
			if targetEdge, _, err = readEdgeTx(tx, ref); err != nil {
				return err
			}
		}

		callerUpdates := []firestore.Update{
			{Path: "blocked", Value: firestore.ArrayUnion(targetUID)},
			{Path: "updatedAt", Value: now},
		}
		if callerWasFollowing {
			callerUpdates = append(callerUpdates, firestore.Update{Path: "following", Value: firestore.ArrayRemove(targetUID)})
		}
		if callerRequested {
			callerUpdates = append(callerUpdates, firestore.Update{Path: "requested", Value: firestore.ArrayRemove(targetUID)})
		}
		b.Update(r.graphRef(callerUID), callerUpdates)

		targetUpdates := []firestore.Update{{Path: "updatedAt", Value: now}}
		if blockedByOverflow {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "blockedByOverflow", Value: true})
		} else {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "blockedBy", Value: firestore.ArrayUnion(callerUID)})
		}
		if targetWasFollowing {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "following", Value: firestore.ArrayRemove(callerUID)})
		}
		if targetRequested {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "requested", Value: firestore.ArrayRemove(callerUID)})
		}
		b.Update(r.graphRef(targetUID), targetUpdates)

		if callerWasFollowing {
			ref, err := r.followRef(callerUID, targetUID)
			if err != nil {
				return err
			}
			b.Delete(ref, firestore.Exists)
		}
		if targetWasFollowing {
			ref, err := r.followRef(targetUID, callerUID)
			if err != nil {
				return err
			}
			b.Delete(ref, firestore.Exists)
		}
		requestsGone := 0
		if callerRequested {
			ref, err := r.requestRef(callerUID, targetUID)
			if err != nil {
				return err
			}
			b.Delete(ref)
			requestsGone++
		}
		if targetRequested {
			ref, err := r.requestRef(targetUID, callerUID)
			if err != nil {
				return err
			}
			b.Delete(ref)
			requestsGone++
		}

		// Counter decrements, combined per doc: at most one Update() per user doc.
		callerFollowingDelta, callerFollowersDelta := int64(0), int64(0)
		targetFollowingDelta, targetFollowersDelta := int64(0), int64(0)
		if callerWasFollowing {
			callerFollowingDelta--
			targetFollowersDelta--
		}
		if targetWasFollowing {
			targetFollowingDelta--
			callerFollowersDelta--
		}
		if callerFollowingDelta != 0 || callerFollowersDelta != 0 {
			r.counters.AddCounts(b, callerUID, callerFollowingDelta, callerFollowersDelta)
		}
		if targetFollowingDelta != 0 || targetFollowersDelta != 0 {
			r.counters.AddCounts(b, targetUID, targetFollowingDelta, targetFollowersDelta)
		}
		// A block removes the follows both ways: each side that lost a follower records it (creator stats, F2), next to
		// its own AddCounts Update: a same-day follow takes its gain back, an older one is a loss (followerExit).
		if targetWasFollowing { // the caller lost the follower, the target
			gained, lost := followerExit(targetEdge.CreatedAt, now)
			r.stageFollowers(b, callerUID, targetUID, now, gained, lost)
		}
		if callerWasFollowing { // the target lost the follower, the caller; the caller's exit counts toward the churn cap
			gained, lost := followerExit(callerEdge.CreatedAt, now)
			r.stageFollowers(b, targetUID, callerUID, now, gained, lost)
			if err := r.stageFollowChurn(b, callerUID, targetUID, now); err != nil {
				return err
			}
		}
		if b.Err() != nil {
			return b.Err()
		}

		result = BlockResult{
			Outcome:              OutcomeCreated,
			Relationship:         Relationship{UserID: targetUID, FollowState: FollowStateNone, Blocking: true, Muting: callerDoc.hasMuted(targetUID)},
			CallerWasFollowing:   callerWasFollowing,
			TargetWasFollowing:   targetWasFollowing,
			BlockedByOverflowHit: blockedByOverflow,
			RequestsGone:         requestsGone,
		}
		return nil
	})
	if err != nil {
		return BlockResult{}, err
	}
	return result, nil
}

// Unblock: fresh read of the caller graph; not blocking => nothing is written.
// Does not restore follows (so FollowState is always NONE on success — a block always removed any prior
// edge in both directions, and Unblock never restores it).
func (r *FirestoreRepo) Unblock(ctx context.Context, callerUID, targetUID string, now time.Time) (Relationship, bool, error) {
	var rel Relationship
	changed := false
	err := r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		callerDoc, _, err := r.getGraphTx(ctx, tx, callerUID)
		if err != nil {
			return err
		}
		if !callerDoc.hasBlocked(targetUID) {
			rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Muting: callerDoc.hasMuted(targetUID)}
			return nil
		}
		_, targetExists, err := r.getGraphTxExists(ctx, tx, targetUID)
		if err != nil {
			return err
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Update(r.graphRef(callerUID), []firestore.Update{
			{Path: "blocked", Value: firestore.ArrayRemove(targetUID)},
			{Path: "updatedAt", Value: now},
		})
		if targetExists {
			b.Update(r.graphRef(targetUID), []firestore.Update{
				{Path: "blockedBy", Value: firestore.ArrayRemove(callerUID)},
			})
		}
		if b.Err() != nil {
			return b.Err()
		}
		changed = true
		rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Muting: callerDoc.hasMuted(targetUID)}
		return nil
	})
	if err != nil {
		return Relationship{}, false, err
	}
	return rel, changed, nil
}

// Mute: transaction reads caller graph, then target graph (existence only);
// writes caller graph (muted +=). Same rule and order as Block: a target with no
// graph/{target} doc => ErrNotFoundOrBlocked (NOT_FOUND), nothing written. The target doc's
// CONTENT is never inspected (in particular not blockedBy), so muting someone who blocked you is OK and
// indistinguishable from muting a stranger (D9; no oracle, no timing difference). Cap 2,000 muted =>
// LIMIT_REACHED. Replay (already muting) => nothing written.
func (r *FirestoreRepo) Mute(ctx context.Context, callerUID, targetUID string, now time.Time) (Relationship, MutationOutcome, error) {
	var rel Relationship
	outcome := OutcomeCreated
	err := r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		callerDoc, _, err := r.getGraphTx(ctx, tx, callerUID)
		if err != nil {
			return err
		}
		_, targetExists, err := r.getGraphTxExists(ctx, tx, targetUID)
		if err != nil {
			return err
		}
		if !targetExists {
			return ErrNotFoundOrBlocked
		}
		if callerDoc.hasMuted(targetUID) {
			outcome = OutcomeReplay
			rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Blocking: callerDoc.hasBlocked(targetUID), Muting: true}
			return nil
		}
		if len(callerDoc.Muted) >= maxMuted {
			return &LimitReachedError{Limit: "muted"}
		}

		b := store.NewFirestoreTxBatch(tx)
		b.Update(r.graphRef(callerUID), []firestore.Update{
			{Path: "muted", Value: firestore.ArrayUnion(targetUID)},
			{Path: "updatedAt", Value: now},
		})
		if b.Err() != nil {
			return b.Err()
		}

		outcome = OutcomeCreated
		rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Blocking: callerDoc.hasBlocked(targetUID), Muting: true}
		return nil
	})
	if err != nil {
		return Relationship{}, "", err
	}
	return rel, outcome, nil
}

// Unmute: fresh read of the caller graph; not muting => nothing is written.
func (r *FirestoreRepo) Unmute(ctx context.Context, callerUID, targetUID string, now time.Time) (Relationship, bool, error) {
	var rel Relationship
	changed := false
	err := r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		callerDoc, _, err := r.getGraphTx(ctx, tx, callerUID)
		if err != nil {
			return err
		}
		if !callerDoc.hasMuted(targetUID) {
			rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Blocking: callerDoc.hasBlocked(targetUID)}
			return nil
		}
		b := store.NewFirestoreTxBatch(tx)
		b.Update(r.graphRef(callerUID), []firestore.Update{
			{Path: "muted", Value: firestore.ArrayRemove(targetUID)},
			{Path: "updatedAt", Value: now},
		})
		if b.Err() != nil {
			return b.Err()
		}
		changed = true
		rel = Relationship{UserID: targetUID, FollowState: followStateOf(callerDoc, targetUID), Blocking: callerDoc.hasBlocked(targetUID)}
		return nil
	})
	if err != nil {
		return Relationship{}, false, err
	}
	return rel, changed, nil
}
