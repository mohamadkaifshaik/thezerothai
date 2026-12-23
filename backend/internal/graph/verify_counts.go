// verify_counts.go is the production repair path for follower/following counter drift (M2): `opsctl graph-verify`
// counts one account's follows docs (aggregation queries: 1 read per 1,000 docs), compares them with the stored
// users/{uid}.followersCount / followingCount and with the graph/{uid}.following array, and with write=true sets the
// stored counters to the counted values in one transaction (a concurrent Follow or Unfollow conflicts and the repair
// retries). It never touches edges or arrays: an array/edge mismatch is reported and healed by Block / Unfollow
// (HealOutgoing) or by hand.
package graph

import (
	"context"
	"fmt"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// CountReport is one account's counters as stored and as counted.
type CountReport struct {
	UID                   string
	StoredFollowers       int64
	StoredFollowing       int64
	CountedFollowers      int64 // follows docs with followeeId == uid
	CountedFollowing      int64 // follows docs with followerId == uid
	FollowingArrayEntries int64 // len(graph/{uid}.following)
	Repaired              bool
}

// InStep reports whether the stored counters equal the counted edges and the following array agrees.
func (c CountReport) InStep() bool {
	return c.StoredFollowers == c.CountedFollowers && c.StoredFollowing == c.CountedFollowing &&
		c.FollowingArrayEntries == c.CountedFollowing
}

// ErrUserNotFound: users/{uid} does not exist (graph-verify has nothing to compare against).
var ErrUserNotFound = fmt.Errorf("graph: user not found")

// VerifyCounts counts uid's follows docs both ways and compares them with users/{uid}; write=true repairs the stored
// counters inside a transaction.
func (r *FirestoreRepo) VerifyCounts(ctx context.Context, uid string, write bool) (CountReport, error) {
	rep := CountReport{UID: uid}
	count := func(ctx context.Context, tx *firestore.Transaction, field string) (int64, error) {
		q := r.client.Collection(followsCollection).Where(field, "==", uid)
		aq := q.NewAggregationQuery().WithCount("n")
		if tx != nil {
			aq = aq.Transaction(tx)
		}
		res, err := aq.Get(ctx)
		if err != nil {
			return 0, err
		}
		v, ok := res["n"]
		if !ok {
			return 0, fmt.Errorf("graph: count result missing")
		}
		if n, ok := v.(interface{ GetIntegerValue() int64 }); ok {
			return n.GetIntegerValue(), nil
		}
		if n, ok := v.(int64); ok {
			return n, nil
		}
		return 0, fmt.Errorf("graph: unexpected count type %T", v)
	}
	body := func(ctx context.Context, tx *firestore.Transaction) error {
		rep = CountReport{UID: uid}
		var snap *firestore.DocumentSnapshot
		var err error
		userRef := r.client.Collection("users").Doc(uid)
		if tx != nil {
			snap, err = tx.Get(userRef)
		} else {
			snap, err = userRef.Get(ctx)
		}
		if status.Code(err) == codes.NotFound {
			return ErrUserNotFound
		}
		if err != nil {
			return err
		}
		rep.StoredFollowers = intField(snap, "followersCount")
		rep.StoredFollowing = intField(snap, "followingCount")
		// Follows of a very popular account may still wait in its pending documents (hotcount): they are part of the stored
		// count, and a repair sets the counted value, which has them, so it takes them away in the same transaction.
		waiting, pending, err := hotcount.Pending(ctx, r.client, tx, identity.FollowersFamily, uid)
		if err != nil {
			return err
		}
		rep.StoredFollowers += waiting
		var g doc
		if tx != nil {
			g, _, err = r.getGraphTx(ctx, tx, uid)
		} else {
			g, err = r.getGraph(ctx, uid)
		}
		if err != nil {
			return err
		}
		rep.FollowingArrayEntries = int64(len(g.Following))
		if rep.CountedFollowers, err = count(ctx, tx, "followeeId"); err != nil {
			return err
		}
		if rep.CountedFollowing, err = count(ctx, tx, "followerId"); err != nil {
			return err
		}
		if tx == nil || (rep.StoredFollowers == rep.CountedFollowers && rep.StoredFollowing == rep.CountedFollowing) {
			return nil
		}
		rep.Repaired = true
		for _, ref := range pending {
			if err := tx.Delete(ref); err != nil {
				return err
			}
		}
		return tx.Update(userRef, []firestore.Update{
			{Path: "followersCount", Value: rep.CountedFollowers},
			{Path: "followingCount", Value: rep.CountedFollowing},
		})
	}
	var err error
	if write {
		err = r.runTx(ctx, body)
	} else {
		err = body(ctx, nil)
	}
	if err != nil {
		if err == ErrUserNotFound {
			return CountReport{}, err
		}
		return CountReport{}, logger.RedactErr(fmt.Errorf("graph: verify counts: %w", err), uid)
	}
	return rep, nil
}

func intField(s *firestore.DocumentSnapshot, field string) int64 {
	v, err := s.DataAt(field)
	if err != nil {
		return 0
	}
	if n, ok := v.(int64); ok {
		return n
	}
	return 0
}
