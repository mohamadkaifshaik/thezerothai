// follow_churn.go keeps one account's follow / unfollow toggling of another from distorting that account's creator stats
// or being used to spam it (Creator Studio, F2).
//
// Two rules, both enforced in the transaction or batch that already writes the edge:
//
//  1. Stats stay net. followersGained / followersLost are gross counters, so pressing Follow and Unfollow twenty times used
//     to read "gained 20, lost 19". Removing a follow that was made on the same IST day now takes that day's gain back
//     (followerExit) instead of adding a loss: a same-day follow and unfollow of one pair nets to nothing. A follow that
//     lasted past midnight is a real gain on its day and a real loss on the day it ended.
//  2. Churn is capped. Each unfollow (or withdrawn request) of a pair adds one to followChurn/{follower}_{followee}_{day},
//     and Follow refuses a pair that has already exited maxFollowChurnPerPairPerDay times today (IST), with the
//     LimitReachedError "follow_churn". The cap is shared by every instance because the counter lives in Firestore,
//     unlike the per-instance token buckets.
//
// The churn docs expire by TTL (expireAt, collection group followChurn in infra/terraform/modules/firestore); the code
// never relies on the TTL, because the day is part of the doc id.
package graph

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	followChurnCollection = "followChurn"

	// maxFollowChurnPerPairPerDay is how many times one account may exit (unfollow or withdraw a request to) the same
	// account in one IST day before it cannot follow it again until tomorrow. A mis-tap or two stays free.
	maxFollowChurnPerPairPerDay = 5

	// LimitFollowChurn is LimitReachedError.Limit (metadata "limit") of a pair over the cap.
	LimitFollowChurn = "follow_churn"

	// followChurnTTL is how long past the write a churn doc lives: the rest of its IST day plus a day of slack.
	followChurnTTL = 48 * time.Hour
)

// followerExit is the creator-stats change for the followee of removing a follow that was created at createdAt, at now.
// Same IST day: the day's gain is taken back. Otherwise (an older follow, one of unknown age, or a clock-skewed future
// one): a loss.
func followerExit(createdAt, now time.Time) (gained, lost int64) {
	if !createdAt.IsZero() && identity.StatsDay(createdAt) == identity.StatsDay(now) {
		return -1, 0
	}
	return 0, 1
}

// churnRef is followChurn/{follower}_{followee}_{day}. A uid never holds '_' (edgeID refuses it), so the id is
// unambiguous.
func (r *FirestoreRepo) churnRef(followerUID, followeeUID, day string) (*firestore.DocumentRef, error) {
	id, err := edgeID(followerUID, followeeUID)
	if err != nil {
		return nil, err
	}
	return r.client.Collection(followChurnCollection).Doc(id + "_" + day), nil
}

// followChurnData is the MergeAll data that counts one more exit of the pair on day.
func followChurnData(followerUID, followeeUID, day string, now time.Time) map[string]any {
	return map[string]any{
		"followerId": followerUID,
		"followeeId": followeeUID,
		"day":        day,
		"n":          firestore.Increment(1),
		"expireAt":   now.UTC().Add(followChurnTTL),
	}
}

// stageFollowChurn appends the exit count of followerUID leaving followeeUID. A blind write (no read, no precondition),
// so it fits the blind Unfollow / WithdrawRequest batches; it carries no precondition of its own and is only staged next
// to a delete that does.
func (r *FirestoreRepo) stageFollowChurn(b store.Batch, followerUID, followeeUID string, now time.Time) error {
	day := identity.StatsDay(now)
	ref, err := r.churnRef(followerUID, followeeUID, day)
	if err != nil {
		return err
	}
	b.Set(ref, followChurnData(followerUID, followeeUID, day, now), firestore.MergeAll)
	return nil
}

// checkFollowChurn refuses a Follow of a pair that is over today's cap. It reads the pair's churn doc through tx, so a
// concurrent exit conflicts with the transaction and the retry sees it; call it before the transaction's first write.
func (r *FirestoreRepo) checkFollowChurn(tx *firestore.Transaction, followerUID, followeeUID string, now time.Time) error {
	ref, err := r.churnRef(followerUID, followeeUID, identity.StatsDay(now))
	if err != nil {
		return err
	}
	snap, err := tx.Get(ref)
	if status.Code(err) == codes.NotFound {
		return nil
	}
	if err != nil {
		return fmt.Errorf("graph: read follow churn: %w", err)
	}
	n, err := snap.DataAt("n")
	if err != nil {
		return nil // a doc without a counter has counted nothing
	}
	if count, _ := n.(int64); count >= maxFollowChurnPerPairPerDay {
		return &LimitReachedError{Limit: LimitFollowChurn}
	}
	return nil
}

// readEdgeDoc reads one follows/{id} doc (not in a transaction) for Unfollow: found is false when it is absent.
func (r *FirestoreRepo) readEdgeDoc(ctx context.Context, ref *firestore.DocumentRef) (followDoc, bool, error) {
	snap, err := ref.Get(ctx)
	if status.Code(err) == codes.NotFound {
		return followDoc{}, false, nil
	}
	if err != nil {
		return followDoc{}, false, err
	}
	var d followDoc
	if err := snap.DataTo(&d); err != nil {
		return followDoc{}, false, fmt.Errorf("graph: decode follow edge: %w", err)
	}
	return d, true, nil
}

// readEdgeTx reads one follows/{id} doc through tx: found is false when it is absent.
func readEdgeTx(tx *firestore.Transaction, ref *firestore.DocumentRef) (followDoc, bool, error) {
	snap, err := tx.Get(ref)
	if status.Code(err) == codes.NotFound {
		return followDoc{}, false, nil
	}
	if err != nil {
		return followDoc{}, false, err
	}
	var d followDoc
	if err := snap.DataTo(&d); err != nil {
		return followDoc{}, false, fmt.Errorf("graph: decode follow edge: %w", err)
	}
	return d, true, nil
}

// followChurnPurgePage is how many churn docs one purge batch deletes (1 operation each; Firestore's batch limit is 500).
const followChurnPurgePage = 500

func churnPhaseName(outgoing bool) string {
	if outgoing {
		return "churn_outgoing"
	}
	return "churn_incoming"
}

// purgeChurnPage deletes up to followChurnPurgePage churn docs on one side of uid (followerId or followeeId == uid, the
// automatic single-field indexes) in one batch and reports how many it deleted. The account-deletion step calls it until
// a page comes back short.
func (r *FirestoreRepo) purgeChurnPage(ctx context.Context, uid string, outgoing bool) (int, error) {
	field := "followeeId"
	if outgoing {
		field = "followerId"
	}
	snaps, err := r.client.Collection(followChurnCollection).Where(field, "==", uid).Limit(followChurnPurgePage).Documents(ctx).GetAll()
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("graph: purge follow churn query: %w", err), uid)
	}
	if len(snaps) == 0 {
		return 0, nil
	}
	b := store.NewFirestoreBatch(r.client)
	for _, s := range snaps {
		b.Delete(s.Ref) // no precondition: a doc the TTL already removed is fine
	}
	if err := b.Commit(ctx); err != nil {
		// Firestore's message names the documents, whose ids hold both uids.
		return 0, logger.RedactErr(fmt.Errorf("graph: purge follow churn: %w", err), uid)
	}
	return len(snaps), nil
}
