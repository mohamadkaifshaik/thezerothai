// repo_hosted.go is the storage of ListHostedBeacons: the public plans of one organiser, and how many they have hosted.
// Plans are deleted 30 days after their start, so the number is its own document, users/{uid}/beaconStats/hosted
// {hosted}, moved in the transaction that changes a plan. A plan is counted while it is public, not cancelled and not
// hidden (beaconDoc.counts); beaconDoc.Counted says whether it is in the number now, so no step can count a plan twice
// or take away one that was never added (a plan from before this shipped).
package beacons

import (
	"context"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

const (
	statsSubcollection = "beaconStats"
	hostedDoc          = "hosted"

	// hostedUpcomingMax is above any organiser's cap of live plans; hostedPastMax bounds the reads of the past ones.
	hostedUpcomingMax = 20
	hostedPastMax     = 50
)

type hostedStats struct {
	Hosted int64 `firestore:"hosted"`
}

// HostedQuery is one read of an organiser's OPEN and FULL plans: ending after Now, or ended within ExpireAfterStart of it.
type HostedQuery struct {
	UID  string
	Now  time.Time
	Past bool
}

func (r *FirestoreRepo) hostedRef(uid string) *firestore.DocumentRef {
	return r.client.Collection(usersCollection).Doc(uid).Collection(statsSubcollection).Doc(hostedDoc)
}

// counts reports whether the plan belongs in its organiser's number.
func (d *beaconDoc) counts() bool {
	return d.CommunityID == "" && d.Status != string(StatusCancelled) && !d.Hidden
}

// recount moves d.Counted to what the plan now is and stages the organiser's number with it; nil when nothing moved.
// Stage the answer on the beacon in the same transaction.
func (r *FirestoreRepo) recount(b store.Batch, d *beaconDoc) []firestore.Update {
	want := d.counts()
	if want == d.Counted || d.OrganiserID == "" {
		return nil
	}
	d.Counted = want
	step, value := 1, any(true)
	if !want {
		step, value = -1, firestore.Delete
	}
	b.Set(r.hostedRef(d.OrganiserID), map[string]any{"hosted": firestore.Increment(step)}, firestore.MergeAll)
	return []firestore.Update{{Path: "counted", Value: value}}
}

// HostedCount implements Repo: 1 read; 0 when there is no number yet.
func (r *FirestoreRepo) HostedCount(ctx context.Context, uid string) (int64, error) {
	if err := r.readable(); err != nil {
		return 0, err
	}
	snap, err := r.hostedRef(uid).Get(ctx)
	if status.Code(err) == codes.NotFound {
		return 0, nil
	}
	if err != nil {
		return 0, logger.RedactErr(fmt.Errorf("beacons: read hosted count: %w", err), uid)
	}
	var s hostedStats
	if err := snap.DataTo(&s); err != nil {
		return 0, logger.RedactErr(fmt.Errorf("beacons: decode hosted count: %w", err), uid)
	}
	return max(s.Hosted, 0), nil
}

// ListHosted implements Repo over the (organiserId, status, endAt) index. Community and hidden plans are returned; the
// service drops them. The past ones come newest first, but the index only runs oldest first: a read that finds more than
// hostedPastMax goes on from its middle until the newest are in one, so the usual host costs one read.
func (r *FirestoreRepo) ListHosted(ctx context.Context, q HostedQuery) ([]Beacon, error) {
	if err := r.readable(); err != nil {
		return nil, err
	}
	base := r.col().Where("organiserId", "==", q.UID).Where("status", "in", liveStatuses)
	if !q.Past {
		return r.hostedRows(ctx, q.UID, base.Where("endAt", ">", q.Now.UTC()).OrderBy("endAt", firestore.Asc).Limit(hostedUpcomingMax))
	}
	from := q.Now.Add(-ExpireAfterStart).UTC()
	for {
		rows, err := r.hostedRows(ctx, q.UID, base.Where("endAt", ">", from).Where("endAt", "<=", q.Now.UTC()).OrderBy("endAt", firestore.Asc).Limit(hostedPastMax+1))
		if err != nil {
			return nil, err
		}
		if len(rows) <= hostedPastMax {
			slices.Reverse(rows)
			return rows, nil
		}
		from = rows[hostedPastMax/2].EndAt
	}
}

func (r *FirestoreRepo) hostedRows(ctx context.Context, uid string, q firestore.Query) ([]Beacon, error) {
	docs, err := q.Documents(ctx).GetAll()
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("beacons: list hosted: %w", err), uid)
	}
	out := make([]Beacon, 0, len(docs))
	for _, s := range docs {
		var d beaconDoc
		if err := s.DataTo(&d); err != nil {
			return nil, logger.RedactErr(fmt.Errorf("beacons: decode beacon: %w", err), s.Ref.ID)
		}
		out = append(out, d.beacon(s.Ref.ID))
	}
	return out, nil
}
