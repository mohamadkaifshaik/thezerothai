//go:build integration

package posts

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// TestIntegration_TopPostsByViews (Phase C, C2): Q-TP returns the author's visible, non-REPOST posts with views, most
// viewed first; hidden posts (both moderation states), REPOSTs, posts without a viewCount and other authors' posts are
// skipped, and the overfetch still fills the list when the most viewed rows are hidden.
func TestIntegration_TopPostsByViews(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	r := NewFirestoreRepo(client)
	at := time.Date(2026, 11, 15, 9, 0, 0, 0, time.UTC)
	seed := func(id, author string, kind Kind, mod Moderation, views int64) {
		t.Helper()
		doc := map[string]any{"authorId": author, "kind": string(kind), "text": "t " + id, "createdAt": at}
		if views >= 0 {
			doc["viewCount"] = views
		}
		if mod != ModerationNone {
			doc["moderation"] = string(mod)
		}
		if _, err := client.Collection(postsCollection).Doc(id).Set(ctx, doc); err != nil {
			t.Fatal(err)
		}
	}
	// The two most viewed rows are dropped, so a limit-1 read of exactly one row would come back empty; the overfetch
	// (3 rows for limit 1) reaches the third.
	seed("taken", "alice", KindPost, ModerationTakenDown, 900)
	seed("repost", "alice", KindRepost, ModerationNone, 700)
	seed("best", "alice", KindPost, ModerationNone, 50)
	seed("quote", "alice", KindQuote, ModerationNone, 40)
	seed("suspended", "alice", KindPost, ModerationSuspendedAuthor, 30)
	seed("zero", "alice", KindPost, ModerationNone, 0)
	seed("unrolled", "alice", KindPost, ModerationNone, -1) // no viewCount field
	seed("bobs", "bob", KindPost, ModerationNone, 5000)

	ids := func(limit int) []string {
		t.Helper()
		ps, err := r.TopPostsByViews(ctx, "alice", limit)
		if err != nil {
			t.Fatalf("TopPostsByViews(%d): %v", limit, err)
		}
		out := make([]string, len(ps))
		for i, p := range ps {
			out[i] = p.ID
		}
		return out
	}
	if got := fmt.Sprint(ids(5)); got != "[best quote]" {
		t.Errorf("limit 5 = %s, want [best quote]", got)
	}
	if got := fmt.Sprint(ids(1)); got != "[best]" {
		t.Errorf("limit 1 = %s, want [best] (the overfetch reads past the hidden rows)", got)
	}
	if ps, err := r.TopPostsByViews(ctx, "nobody", 5); err != nil || len(ps) != 0 {
		t.Errorf("an author with no posts = %v, %v; want none", ps, err)
	}
}
