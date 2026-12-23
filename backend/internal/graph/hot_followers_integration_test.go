//go:build integration

package graph_test

import (
	"context"
	"fmt"
	"testing"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
)

func (w wired) pendingDocs(t *testing.T) int {
	t.Helper()
	docs, err := w.client.Collection(hotcount.Collection).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatal(err)
	}
	return len(docs)
}

func (w wired) foldFollowers(t *testing.T) {
	t.Helper()
	if _, err := hotcount.Fold(context.Background(), w.client, identity.FollowersFamily); err != nil {
		t.Fatal(err)
	}
}

// Below the threshold follows write the account; from it on they and the unfollows go to the pending documents, and the
// count is whole again after the fold. newWired's closing sweep checks every count against the edges.
func TestHotFollowers_Integration(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	w.graph.repo.SetHotFollowers(hotcount.New(w.client, identity.FollowersFamily, 2), func(ctx context.Context, uid string) int64 {
		_, n := rawCounts(t, w, uid)
		return n
	})
	mustCreateProfile(t, w.identity, "star", "star")
	for i := range 6 {
		uid := fmt.Sprintf("fan%d", i)
		mustCreateProfile(t, w.identity, uid, uid)
		if rel, err := w.graph.Follow(ctx, uid, key1, "star"); err != nil || rel.UserID != "star" {
			t.Fatalf("follow %d: %+v, %v", i, rel, err)
		}
	}
	if _, n := rawCounts(t, w, "star"); n != 2 || w.pendingDocs(t) == 0 {
		t.Fatalf("stored followers = %d with %d pending documents, want 2 and the other 4 pending", n, w.pendingDocs(t))
	}
	if _, err := w.graph.Unfollow(ctx, "fan0", key2, "star"); err != nil {
		t.Fatal(err)
	}
	if _, err := w.graph.Unfollow(ctx, "fan0", key2, "star"); err != nil { // a repeat moves nothing
		t.Fatal(err)
	}
	if _, n := rawCounts(t, w, "star"); n != 2 {
		t.Fatalf("the unfollow of a hot account wrote its document: %d", n)
	}

	// The operator's check counts what is pending as stored, so a hot account is not drift.
	if rep, err := w.graph.repo.VerifyCounts(ctx, "star", false); err != nil || !rep.InStep() || rep.StoredFollowers != 5 {
		t.Fatalf("verify = %+v, %v; want in step at 5", rep, err)
	}
	w.foldFollowers(t)
	if _, n := rawCounts(t, w, "star"); n != 5 || w.pendingDocs(t) != 0 {
		t.Fatalf("after the fold: %d followers, %d pending documents; want 5 and 0", n, w.pendingDocs(t))
	}
}

// A repair sets the counted value, which already has the pending follows, so the next fold must not add them again.
func TestHotFollowers_Integration_RepairTakesPending(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	w.graph.repo.SetHotFollowers(hotcount.New(w.client, identity.FollowersFamily, 1), nil)
	for _, u := range []string{"star", "fana", "fanb", "fanc"} {
		mustCreateProfile(t, w.identity, u, u)
	}
	for _, u := range []string{"fana", "fanb", "fanc"} {
		if _, err := w.graph.Follow(ctx, u, key1, "star"); err != nil {
			t.Fatal(err)
		}
	}
	setCount(t, w, "star", -7)
	if rep, err := w.graph.repo.VerifyCounts(ctx, "star", true); err != nil || !rep.Repaired {
		t.Fatalf("repair = %+v, %v", rep, err)
	}
	w.foldFollowers(t)
	if _, n := rawCounts(t, w, "star"); n != 3 {
		t.Fatalf("followers = %d after a repair and a fold, want 3", n)
	}
}

func setCount(t *testing.T, w wired, uid string, n int64) {
	t.Helper()
	if _, err := w.client.Collection("users").Doc(uid).Update(context.Background(), []firestore.Update{{Path: "followersCount", Value: n}}); err != nil {
		t.Fatal(err)
	}
}
