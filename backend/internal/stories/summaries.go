package stories

import (
	"context"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
)

// SummaryCacheTTL is how long an instance keeps a story summary it read (a status, scam mark or published count
// changed meanwhile shows within it), and SummaryCacheEntries how many it keeps.
const (
	SummaryCacheTTL     = 30 * time.Second
	SummaryCacheEntries = 5000
)

// NewSummaries builds the posts.StorySummaries seam over Firestore: one GetAll of the story docs a page needs that this
// instance has not read in the last SummaryCacheTTL (the feed's only Full Story read; nodes are never read for a feed).
// A failed read is tried once more before it fails (a failure renders no pill, so a scam warning would vanish).
func NewSummaries(client *firestore.Client) posts.StorySummaries {
	return summaries{repo: &firestoreRepo{client: client}, cache: cache.New[string, cachedSummary](SummaryCacheEntries, SummaryCacheTTL)}
}

type summaries struct {
	repo  repository
	cache *cache.LRU[string, cachedSummary]
}

// cachedSummary is one story's summary, or (ok false) the answer that the story does not exist.
type cachedSummary struct {
	s  posts.StorySummary
	ok bool
}

func (s summaries) Summaries(ctx context.Context, storyIDs []string) (map[string]posts.StorySummary, error) {
	out := make(map[string]posts.StorySummary, len(storyIDs))
	var missing []string
	for _, id := range storyIDs {
		if s.cache != nil {
			if c, hit := s.cache.Get(id); hit {
				if c.ok {
					out[id] = c.s
				}
				continue
			}
		}
		missing = append(missing, id)
	}
	if len(missing) == 0 {
		return out, nil
	}
	docs, err := s.repo.summaries(ctx, missing)
	if err != nil && ctx.Err() == nil {
		docs, err = s.repo.summaries(ctx, missing) // one retry: a transient error must not hide a scam warning
	}
	if err != nil {
		return nil, err
	}
	for _, id := range missing {
		d, ok := docs[id]
		var c cachedSummary
		if ok {
			w := summaryToWire(d)
			c = cachedSummary{ok: true, s: posts.StorySummary{
				StoryID: id, Title: w.GetTitle(), Status: w.GetStatus(), Type: w.GetStoryType(),
				PublishedNodeCount: w.GetPublishedNodeCount(), PendingNodeCount: w.GetPendingNodeCount(),
				IsMisleading: w.GetIsMisleading(), Lead: visibleLead(d),
			}}
			out[id] = c.s
		}
		if s.cache != nil {
			s.cache.Set(id, c)
		}
	}
	return out, nil
}
