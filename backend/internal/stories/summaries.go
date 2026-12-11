package stories

import (
	"context"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// NewSummaries builds the posts.StorySummaries seam over Firestore: one GetAll of story docs per page of posts (the
// feed's only Full Story read; nodes are never read for a feed).
func NewSummaries(client *firestore.Client) posts.StorySummaries {
	return summaries{repo: &firestoreRepo{client: client}}
}

type summaries struct{ repo repository }

func (s summaries) Summaries(ctx context.Context, storyIDs []string) (map[string]posts.StorySummary, error) {
	docs, err := s.repo.summaries(ctx, storyIDs)
	if err != nil {
		return nil, err
	}
	out := make(map[string]posts.StorySummary, len(docs))
	for id, d := range docs {
		w := summaryToWire(d)
		out[id] = posts.StorySummary{
			StoryID: id, Title: w.GetTitle(), Status: w.GetStatus(), Type: w.GetStoryType(),
			PublishedNodeCount: w.GetPublishedNodeCount(), IsMisleading: w.GetIsMisleading(),
		}
	}
	return out, nil
}
