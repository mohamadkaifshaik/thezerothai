// repo_recount.go is engagement's side of opsctl recount-likes and recount-reposts (E-05): the count() of a post's likes
// and reposts docs, the truth the post's likeCount and repostCount should match.
package engagement

import (
	"context"
	"fmt"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
)

// CountLikes counts the likes docs of postID (likes where postId == X, automatic index): one aggregation, billed one
// read per 1,000 entries.
func (r *FirestoreRepo) CountLikes(ctx context.Context, postID string) (int64, error) {
	return r.countByPost(ctx, likesCollection, postID)
}

// CountReposts counts the reposts docs of postID (reposts where postId == X, automatic index).
func (r *FirestoreRepo) CountReposts(ctx context.Context, postID string) (int64, error) {
	return r.countByPost(ctx, repostsCollection, postID)
}

func (r *FirestoreRepo) countByPost(ctx context.Context, collection, postID string) (int64, error) {
	if !ids.ValidPostID(postID) {
		return 0, fmt.Errorf("engagement: count %s: invalid post id", collection)
	}
	q := r.client.Collection(collection).Where("postId", "==", postID)
	res, err := q.NewAggregationQuery().WithCount("count").Get(ctx)
	if err != nil {
		return 0, fmt.Errorf("engagement: count %s: %w", collection, err)
	}
	var out struct {
		Count int64 `firestore:"count"`
	}
	if err := res.DataTo(&out); err != nil {
		return 0, fmt.Errorf("engagement: decode %s count: %w", collection, err)
	}
	return out.Count, nil
}
