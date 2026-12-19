package search

import (
	"context"
	"errors"
	"testing"

	storiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/stories/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// storySums answers story summaries from a map, or fails with err.
type storySums struct {
	got map[string]posts.StorySummary
	err error
}

func (s storySums) Summaries(_ context.Context, ids []string) (map[string]posts.StorySummary, error) {
	if s.err != nil {
		return nil, s.err
	}
	out := map[string]posts.StorySummary{}
	for _, id := range ids {
		if v, ok := s.got[id]; ok {
			out[id] = v
		}
	}
	return out, nil
}

func exploreCands(ps ...*posts.Post) []exploreCand {
	out := make([]exploreCand, 0, len(ps))
	for _, p := range ps {
		out = append(out, exploreCand{Post: p})
	}
	return out
}

func candIDs(cs []exploreCand) []string {
	out := make([]string, 0, len(cs))
	for _, c := range cs {
		out = append(out, c.Post.ID)
	}
	return out
}

// Full Story audit Phase D (P1-7): Explore's non-follower sources never show a misleading or scam story, its quotes or
// its reposts, and when the story check fails they show no post that carries a story at all (fail closed).
func TestExploreDropsMisleadingStories(t *testing.T) {
	plain := &posts.Post{ID: "plain"}
	scam := &posts.Post{ID: "scam", StoryID: "s-scam"}
	misleading := &posts.Post{ID: "misleading", StoryID: "s-mis"}
	fine := &posts.Post{ID: "fine", StoryID: "s-ok"}
	quote := &posts.Post{ID: "quote", Embedded: &posts.Embedded{StoryID: "s-scam"}}
	sums := storySums{got: map[string]posts.StorySummary{
		"s-scam": {Status: storiesv1.StoryStatus_STORY_STATUS_SCAM_WARNING},
		"s-mis":  {Status: storiesv1.StoryStatus_STORY_STATUS_DEVELOPING, IsMisleading: true},
		"s-ok":   {Status: storiesv1.StoryStatus_STORY_STATUS_DEVELOPING},
	}}

	r := &postsRuntime{d: PostsDeps{Stories: sums}}
	viral, rec := r.dropMisleading(context.Background(), exploreCands(plain, scam, fine), exploreCands(misleading, quote))
	if got := candIDs(viral); len(got) != 2 || got[0] != "plain" || got[1] != "fine" {
		t.Fatalf("viral = %v, want [plain fine]", got)
	}
	if got := candIDs(rec); len(got) != 0 {
		t.Fatalf("recommended = %v, want none (a misleading story and a quote of a scam)", got)
	}

	failing := &postsRuntime{d: PostsDeps{Stories: storySums{err: errors.New("firestore down")}}}
	viral, rec = failing.dropMisleading(context.Background(), exploreCands(plain, fine, scam), exploreCands(quote))
	if got := candIDs(viral); len(got) != 1 || got[0] != "plain" {
		t.Fatalf("viral after a failed check = %v, want only the post with no story", got)
	}
	if got := candIDs(rec); len(got) != 0 {
		t.Fatalf("recommended after a failed check = %v, want none", got)
	}

	off := &postsRuntime{}
	viral, _ = off.dropMisleading(context.Background(), exploreCands(plain, scam), nil)
	if len(viral) != 2 {
		t.Fatalf("with Full Story unwired nothing is filtered, got %v", candIDs(viral))
	}
}
