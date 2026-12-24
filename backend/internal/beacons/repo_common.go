package beacons

import (
	"context"
	"fmt"
	"slices"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// ParticipantStates implements Repo: the state of those of uids with a row in the plan, 30 to a query, billed as its
// matches (minimum 1).
func (r *FirestoreRepo) ParticipantStates(ctx context.Context, beaconID string, uids []string) (map[string]string, error) {
	if err := r.readable(); err != nil {
		return nil, err
	}
	col := r.ref(beaconID).Collection(participantsSubcollection)
	out := map[string]string{}
	for chunk := range slices.Chunk(uids, amongMax) {
		refs := make([]*firestore.DocumentRef, len(chunk))
		for i, uid := range chunk {
			refs[i] = col.Doc(uid)
		}
		docs, err := col.Where(firestore.DocumentID, "in", refs).Documents(ctx).GetAll()
		if err != nil {
			return nil, logger.RedactErr(fmt.Errorf("beacons: participant states: %w", err), append([]string{beaconID}, uids...)...)
		}
		for _, s := range docs {
			var d participantDoc
			if err := s.DataTo(&d); err != nil {
				return nil, logger.RedactErr(fmt.Errorf("beacons: decode participant: %w", err), beaconID, s.Ref.ID)
			}
			out[s.Ref.ID] = d.State
		}
	}
	return out, nil
}

// ListHostedAmong implements Repo over the (organiserId, status, endAt) index: the OPEN and FULL plans of uids (at most
// hostsPerQuery) that end after now, the first to end first.
func (r *FirestoreRepo) ListHostedAmong(ctx context.Context, uids []string, now time.Time, limit int) ([]Beacon, error) {
	if err := r.readable(); err != nil {
		return nil, err
	}
	return r.hostedRows(ctx, "", r.col().Where("organiserId", "in", uids).Where("status", "in", liveStatuses).
		Where("endAt", ">", now.UTC()).OrderBy("endAt", firestore.Asc).Limit(limit))
}
