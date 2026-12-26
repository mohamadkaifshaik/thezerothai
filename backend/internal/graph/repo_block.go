package graph

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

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
	// DriftHealed: an edge doc and its `following` entry disagreed (invariant #1) and this Block repaired both.
	DriftHealed bool
}

// Block runs the whole Block transaction. It always reads the caller graph and the target graph
// (the target graph doubles as the "unknown user" existence check), plus both follows docs whatever the arrays say (2
// reads: the edge docs decide the deletes and the counter decrements, the arrays only the ArrayRemoves, so drift between
// them is healed instead of failing the Block; an edge's age decides how the creator stats count the exit, followerExit). A real block writes the caller graph,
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

		blockedByOverflow := len(targetDoc.BlockedBy) >= maxBlockedBy

		callerRequested := callerDoc.hasRequested(targetUID) // caller -> target request
		targetRequested := targetDoc.hasRequested(callerUID) // target -> caller request

		// Both edge docs are read whatever the arrays say (H1): the edge docs are what the counters count, so they decide
		// the delete and the counter decrement, and the arrays only decide which ArrayRemoves are staged. With the arrays
		// and the edges in step (invariant #1) this is the same write set as before; with drift in either direction the
		// Block still commits and heals it, instead of failing an Exists precondition forever (a user could not block
		// an abuser) or leaving an orphaned edge behind. 2 reads, before the first write of the transaction.
		callerRef, err := r.followRef(callerUID, targetUID)
		if err != nil {
			return err
		}
		targetRef, err := r.followRef(targetUID, callerUID)
		if err != nil {
			return err
		}
		callerEdge, callerWasFollowing, err := readEdgeTx(tx, callerRef) // caller -> target edge
		if err != nil {
			return err
		}
		targetEdge, targetWasFollowing, err := readEdgeTx(tx, targetRef) // target -> caller edge
		if err != nil {
			return err
		}
		callerListed := callerDoc.hasFollowing(targetUID)
		targetListed := targetDoc.hasFollowing(callerUID)
		drift := (callerListed != callerWasFollowing) || (targetListed != targetWasFollowing)

		callerUpdates := []firestore.Update{
			{Path: "blocked", Value: firestore.ArrayUnion(targetUID)},
			{FieldPath: sincePath("blocked", targetUID), Value: now},
			{Path: "updatedAt", Value: now},
		}
		if callerWasFollowing || callerListed {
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
		if targetWasFollowing || targetListed {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "following", Value: firestore.ArrayRemove(callerUID)})
		}
		if targetRequested {
			targetUpdates = append(targetUpdates, firestore.Update{Path: "requested", Value: firestore.ArrayRemove(callerUID)})
		}
		b.Update(r.graphRef(targetUID), targetUpdates)

		// The edges just read inside this transaction: a concurrent delete conflicts with it and the retry re-reads.
		if callerWasFollowing {
			b.Delete(callerRef)
		}
		if targetWasFollowing {
			b.Delete(targetRef)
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
			DriftHealed:          drift,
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
			{FieldPath: sincePath("blocked", targetUID), Value: firestore.Delete},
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
			{FieldPath: sincePath("muted", targetUID), Value: now},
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
			{FieldPath: sincePath("muted", targetUID), Value: firestore.Delete},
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

// HealOutgoing implements Repo: one transaction reads graph/{caller}, follows/{caller}_{target} and
// followRequests/{caller}_{target}; an array entry without its doc is removed in one write. Runs only on the rare path
// where Unfollow found nothing to undo but the caller's cached graph still lists the target (M3). The transaction
// serializes with a concurrent Follow (which reads the same graph doc), so a just-created edge is never undone.
func (r *FirestoreRepo) HealOutgoing(ctx context.Context, callerUID, targetUID string, now time.Time) (bool, error) {
	edgeRef, err := r.followRef(callerUID, targetUID)
	if err != nil {
		return false, err
	}
	reqRef, err := r.requestRef(callerUID, targetUID)
	if err != nil {
		return false, err
	}
	healed := false
	err = r.runTx(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		healed = false
		callerDoc, exists, err := r.getGraphTxExists(ctx, tx, callerUID)
		if err != nil || !exists {
			return err
		}
		_, edgeExists, err := readEdgeTx(tx, edgeRef)
		if err != nil {
			return err
		}
		_, reqExists, err := r.readRequestTx(tx, reqRef)
		if err != nil {
			return err
		}
		updates := []firestore.Update{}
		if callerDoc.hasFollowing(targetUID) && !edgeExists {
			updates = append(updates, firestore.Update{Path: "following", Value: firestore.ArrayRemove(targetUID)})
		}
		if callerDoc.hasRequested(targetUID) && !reqExists {
			updates = append(updates, firestore.Update{Path: "requested", Value: firestore.ArrayRemove(targetUID)})
		}
		if len(updates) == 0 {
			return nil
		}
		updates = append(updates, firestore.Update{Path: "updatedAt", Value: now})
		healed = true
		return tx.Update(r.graphRef(callerUID), updates)
	})
	if err != nil {
		return false, err
	}
	return healed, nil
}

// readRequestTx reports whether followRequests/{id} exists, read through tx.
func (r *FirestoreRepo) readRequestTx(tx *firestore.Transaction, ref *firestore.DocumentRef) (struct{}, bool, error) {
	_, err := tx.Get(ref)
	if status.Code(err) == codes.NotFound {
		return struct{}{}, false, nil
	}
	if err != nil {
		return struct{}{}, false, err
	}
	return struct{}{}, true, nil
}

// sincePath is where graph/{uid} keeps the date of target's entry in the kind array ("blocked" or "muted").
func sincePath(kind, target string) firestore.FieldPath {
	return firestore.FieldPath{kind + "Since", target}
}
