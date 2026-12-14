package media

import (
	"context"
	"fmt"
)

// CountUnscreened counts the media documents still in READY_UNSCREENED (media audit M-20). Nothing produces that status
// any more (FinalizeUpload either screens or refuses), but the read paths still accept it, so they can be removed only
// once this reaches 0 in every project. One aggregation query over the default single-field index on status: Firestore
// bills one read per 1,000 index entries matched.
func (r *FirestoreRepo) CountUnscreened(ctx context.Context) (int64, error) {
	q := r.client.Collection(mediaCollection).Where("status", "==", string(StatusReadyUnscreened))
	res, err := q.NewAggregationQuery().WithCount("count").Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("media: count unscreened: %w", err)
	}
	var out struct {
		Count int64 `firestore:"count"`
	}
	if err := res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("media: decode unscreened count: %w", err)
	}
	return out.Count, nil
}
