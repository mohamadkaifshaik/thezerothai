//go:build integration

package graph_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// TestVerifyCounts_Integration: a drifted (negative) followersCount is reported in a dry run, left alone, and repaired
// to the counted edges with write=true; a consistent account reports InStep and writes nothing.
func TestVerifyCounts_Integration(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	for _, u := range []string{"vca", "vcb", "vcc"} {
		mustCreateProfile(t, w.identity, u, u)
	}
	seedFollow(t, w, "vcb", "vca", time.Now())
	seedFollow(t, w, "vcc", "vca", time.Now())
	seedFollow(t, w, "vca", "vcb", time.Now())

	rep, err := w.graph.repo.VerifyCounts(ctx, "vca", false)
	if err != nil {
		t.Fatal(err)
	}
	if !rep.InStep() || rep.CountedFollowers != 2 || rep.CountedFollowing != 1 {
		t.Fatalf("consistent report = %+v", rep)
	}

	// Drift: followersCount pushed negative.
	if _, err := w.client.Collection("users").Doc("vca").Update(ctx, []firestore.Update{{Path: "followersCount", Value: int64(-3)}}); err != nil {
		t.Fatal(err)
	}
	rep, err = w.graph.repo.VerifyCounts(ctx, "vca", false)
	if err != nil {
		t.Fatal(err)
	}
	if rep.InStep() || rep.StoredFollowers != -3 || rep.Repaired {
		t.Fatalf("dry run report = %+v", rep)
	}
	if _, fers := rawCounts(t, w, "vca"); fers != -3 {
		t.Fatalf("dry run wrote: followersCount = %d", fers)
	}
	rep, err = w.graph.repo.VerifyCounts(ctx, "vca", true)
	if err != nil {
		t.Fatal(err)
	}
	if !rep.Repaired {
		t.Fatalf("write report = %+v, want Repaired", rep)
	}
	if fing, fers := rawCounts(t, w, "vca"); fers != 2 || fing != 1 {
		t.Fatalf("after repair counts = (%d, %d), want (1, 2)", fing, fers)
	}

	if _, err := w.graph.repo.VerifyCounts(ctx, "nobody", false); !errors.Is(err, graph.ErrUserNotFound) {
		t.Fatalf("missing user: err = %v", err)
	}
}

// rawCounts reads users/{uid}'s stored counters directly (GetMe would serve the instance cache).
func rawCounts(t *testing.T, w wired, uid string) (following, followers int64) {
	t.Helper()
	snap, err := w.client.Collection("users").Doc(uid).Get(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	a, _ := snap.DataAt("followingCount")
	b, _ := snap.DataAt("followersCount")
	following, _ = a.(int64)
	followers, _ = b.(int64)
	return following, followers
}
