//go:build integration

package integration

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/internal/search"
)

// staticSignals is the caller's recent engagement, as the apiserver adapter would read it from engagement.
type staticSignals struct{ liked, bookmarked []*posts.Post }

func (s staticSignals) Recent(context.Context, string, int, int) ([]*posts.Post, []*posts.Post, error) {
	return s.liked, s.bookmarked, nil
}

func newFeedInstance(t *testing.T, client *firestore.Client, sig search.AffinitySignals) search.Service {
	t.Helper()
	graphSvc := graph.New(graph.Deps{
		Repo: graph.NewFirestoreRepo(client), Cache: graph.NewCache(time.Minute), Flags: allOn{}, CursorKey: cursorKey,
	})
	postsSvc := posts.New(posts.Deps{Repo: posts.NewFirestoreRepo(client), Cache: posts.NewCache(time.Minute, 20_000, 1_000), Events: posts.NopEvents{}})
	return search.New(allOn{},
		search.WithExploreFeed(search.ExploreFeedDeps{Signals: sig, Hidden: search.NewFirestoreHiddenStore(client)}),
		search.WithPosts(search.PostsDeps{
			Posts: postsSvc, Graph: graphSvc, Viewer: &countingViewer{}, Audience: posts.NewSnapshotAudience(nil), Authors: allActive{},
			CursorKey: cursorKey, TagEntries: 100,
		}))
}

// TestExploreFeed_ViralRecommendedHiddenAndPaging runs ExploreFeed over real documents: media posts of different
// engagement come back viral-first, a post of the liked author is tagged RECOMMENDED, the post the caller hid never
// appears, and the token chain ends with every id seen exactly once.
func TestExploreFeed_ViralRecommendedHiddenAndPaging(t *testing.T) {
	client := newClient(t)
	ctx := context.Background()
	// Posts 1..6: six authors, likes 50..5 (post 2 is the one the caller hides). 7 and 8: no engagement, by the liked
	// author "rec". 9: the liked post (by "rec"), 10: the bookmarked post (by "bm"), both excluded from recommended.
	likes := map[int]int64{1: 50, 2: 40, 3: 30, 4: 20, 5: 10, 6: 5, 7: 0, 8: 0, 9: 1, 10: 1}
	author := map[int]string{1: "a1", 2: "a2", 3: "a3", 4: "a4", 5: "a5", 6: "a6", 7: "rec", 8: "rec", 9: "rec", 10: "bm"}
	likesOf := map[string]int64{}
	for n := 1; n <= 10; n++ {
		seed(t, client, n, author[n], "any", 1, likes[n])
		likesOf[pid(n)] = likes[n]
	}
	if _, err := client.Collection("graph").Doc("u").Set(ctx, map[string]any{
		"blocked": []string{}, "blockedBy": []string{}, "following": []string{}, "muted": []string{},
	}); err != nil {
		t.Fatal(err)
	}

	svc := newFeedInstance(t, client, staticSignals{
		liked:      []*posts.Post{{ID: pid(9), AuthorID: "rec", Hashtags: []string{"liked-tag"}}},
		bookmarked: []*posts.Post{{ID: pid(10), AuthorID: "bm", Hashtags: []string{"bm-tag"}}},
	})
	if err := svc.MarkNotInterested(ctx, "u", pid(2)); err != nil {
		t.Fatalf("MarkNotInterested: %v", err)
	}

	seen := map[string]bool{}
	var viral []int64
	recommended := 0
	token, pages := "", 0
	for {
		resp, err := svc.ExploreFeed(ctx, "u", 3, token)
		if err != nil {
			t.Fatalf("page %d: %v", pages+1, err)
		}
		pages++
		for _, it := range resp.GetItems() {
			id := it.GetPost().GetPost().GetPostId()
			if id == pid(2) {
				t.Fatalf("page %d returned the hidden post", pages)
			}
			if seen[id] {
				t.Fatalf("page %d repeated post %s", pages, id)
			}
			seen[id] = true
			switch it.GetSource() {
			case searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL:
				viral = append(viral, likesOf[id])
			case searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED:
				recommended++
				if id != pid(7) && id != pid(8) {
					t.Fatalf("recommended item %s is not a post of the liked author", id)
				}
			default:
				t.Fatalf("item %s has source %v, want VIRAL or RECOMMENDED", id, it.GetSource())
			}
		}
		token = resp.GetNextPageToken()
		if token == "" {
			break
		}
		if pages > 20 {
			t.Fatal("the token chain did not end")
		}
	}

	if recommended == 0 {
		t.Fatal("no item tagged RECOMMENDED; want the liked author's post")
	}
	for i := 1; i < len(viral); i++ {
		if viral[i] > viral[i-1] {
			t.Fatalf("viral items by likes = %v, want most engaged first", viral)
		}
	}
	if len(viral) == 0 || viral[0] != 50 {
		t.Fatalf("viral items by likes = %v, want to start with the 50-like post", viral)
	}
	if len(seen) != 9 { // ten posts, one hidden
		t.Fatalf("drained %d distinct posts, want 9", len(seen))
	}
}
