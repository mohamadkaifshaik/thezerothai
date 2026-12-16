//go:build integration

// drift_heal_integration_test.go covers the Phase 1 drift repairs: Block commits and heals when an edge doc and the
// `following` array disagree (H1), and Unfollow clears a `following` or `requested` entry that has no doc behind it
// (M3). Every scenario ends with the full invariant sweep (newWired), which proves the drift is gone.
package graph_test

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// TestBlock_Integration_ArrayWithoutEdgeDoc: graph/a.following lists b but follows/a_b is missing. Block used to fail
// its Exists precondition forever; now it commits, removes the entry and moves no counter.
func TestBlock_Integration_ArrayWithoutEdgeDoc(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "drifta", "drifta")
	mustCreateProfile(t, w.identity, "driftb", "driftb")
	seedGraphArrays(t, w.client, "drifta", map[string]interface{}{"following": []string{"driftb"}})

	rel, err := w.graph.Block(ctx, "drifta", key1, "driftb")
	if err != nil {
		t.Fatalf("Block over drift: %v", err)
	}
	if !rel.Blocking || rel.FollowState != graph.FollowStateNone {
		t.Fatalf("relationship = %+v, want blocking and NONE", rel)
	}
	if contains(graphArrays(t, w.client, "drifta")["following"], "driftb") {
		t.Fatal("drifted following entry survived the Block")
	}
	if fing, _ := counts(t, w, "drifta"); fing != 0 {
		t.Fatalf("followingCount = %d, want 0 (no edge doc, no decrement)", fing)
	}
	if _, fers := counts(t, w, "driftb"); fers != 0 {
		t.Fatalf("followersCount = %d, want 0", fers)
	}
}

// TestBlock_Integration_EdgeDocWithoutArray: follows/b_a exists (counted) but graph/b.following lacks a. Block used to
// leave the orphaned edge and its count; now it deletes the edge and decrements both counters exactly once.
func TestBlock_Integration_EdgeDocWithoutArray(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "orpha", "orpha")
	mustCreateProfile(t, w.identity, "orphb", "orphb")
	seedFollow(t, w, "orphb", "orpha", time.Now().Add(-48*time.Hour))
	// Drop only the array entry: the edge doc and both counters stay.
	if _, err := w.client.Collection("graph").Doc("orphb").Update(ctx, []firestore.Update{{Path: "following", Value: firestore.ArrayRemove("orpha")}}); err != nil {
		t.Fatal(err)
	}

	if _, err := w.graph.Block(ctx, "orpha", key1, "orphb"); err != nil {
		t.Fatalf("Block: %v", err)
	}
	if docExists(t, w.client, "follows/orphb_orpha") {
		t.Fatal("orphaned edge survived the Block")
	}
	if fing, _ := counts(t, w, "orphb"); fing != 0 {
		t.Fatalf("orphb followingCount = %d, want 0", fing)
	}
	if _, fers := counts(t, w, "orpha"); fers != 0 {
		t.Fatalf("orpha followersCount = %d, want 0", fers)
	}
}

// TestBlock_Integration_ConsistentMutualFollowUnchanged: the normal path still removes both edges and both counts
// (a regression guard for reading the edges unconditionally).
func TestBlock_Integration_ConsistentMutualFollowUnchanged(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "mutua", "mutua")
	mustCreateProfile(t, w.identity, "mutub", "mutub")
	seedFollow(t, w, "mutua", "mutub", time.Now().Add(-48*time.Hour))
	seedFollow(t, w, "mutub", "mutua", time.Now().Add(-48*time.Hour))

	if _, err := w.graph.Block(ctx, "mutua", key1, "mutub"); err != nil {
		t.Fatal(err)
	}
	for _, uid := range []string{"mutua", "mutub"} {
		if fing, fers := counts(t, w, uid); fing != 0 || fers != 0 {
			t.Fatalf("%s counts = (%d, %d), want (0, 0)", uid, fing, fers)
		}
	}
	// A replay writes nothing and keeps the counts at zero (never negative).
	if _, err := w.graph.Block(ctx, "mutua", key2, "mutub"); err != nil {
		t.Fatal(err)
	}
	if fing, fers := counts(t, w, "mutua"); fing != 0 || fers != 0 {
		t.Fatalf("after replay counts = (%d, %d), want (0, 0)", fing, fers)
	}
}

// TestUnfollow_Integration_HealsFollowingWithoutEdge: graph/a.following lists b with no edge doc. GetRelationships
// said FOLLOWING forever; Unfollow now clears it and moves no counter.
func TestUnfollow_Integration_HealsFollowingWithoutEdge(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "healfa", "healfa")
	mustCreateProfile(t, w.identity, "healfb", "healfb")
	seedGraphArrays(t, w.client, "healfa", map[string]interface{}{"following": []string{"healfb"}})

	rel, err := w.graph.Unfollow(ctx, "healfa", key1, "healfb")
	if err != nil {
		t.Fatalf("Unfollow: %v", err)
	}
	if rel.FollowState != graph.FollowStateNone {
		t.Fatalf("follow state = %v, want NONE", rel.FollowState)
	}
	if contains(graphArrays(t, w.client, "healfa")["following"], "healfb") {
		t.Fatal("drifted following entry survived Unfollow")
	}
	rels, err := w.graph.GetRelationships(ctx, "healfa", []string{"healfb"})
	if err != nil {
		t.Fatal(err)
	}
	if rels[0].FollowState != graph.FollowStateNone {
		t.Fatalf("GetRelationships after heal = %v, want NONE", rels[0].FollowState)
	}
	if fing, _ := counts(t, w, "healfa"); fing != 0 {
		t.Fatalf("followingCount = %d, want 0", fing)
	}
}

// TestUnfollow_Integration_HealsRequestedWithoutDoc: graph/a.requested lists b with no followRequests doc: the user
// was stuck on REQUESTED. Unfollow clears it.
func TestUnfollow_Integration_HealsRequestedWithoutDoc(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "healra", "healra")
	mustCreateProfile(t, w.identity, "healrb", "healrb")
	seedGraphArrays(t, w.client, "healra", map[string]interface{}{"requested": []string{"healrb"}})

	if _, err := w.graph.Unfollow(ctx, "healra", key1, "healrb"); err != nil {
		t.Fatalf("Unfollow: %v", err)
	}
	if contains(graphArrays(t, w.client, "healra")["requested"], "healrb") {
		t.Fatal("drifted requested entry survived Unfollow")
	}
}

// TestUnfollow_Integration_NoDriftWritesNothing: a stranger Unfollow is still a 0-write no-op (no heal attempted).
func TestUnfollow_Integration_NoDriftWritesNothing(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "noopa", "noopa")
	mustCreateProfile(t, w.identity, "noopb", "noopb")
	before, err := w.client.Collection("graph").Doc("noopa").Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := w.graph.Unfollow(ctx, "noopa", key1, "noopb"); err != nil {
		t.Fatal(err)
	}
	after, err := w.client.Collection("graph").Doc("noopa").Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if !after.UpdateTime.Equal(before.UpdateTime) {
		t.Fatal("a no-op Unfollow wrote the caller's graph doc")
	}
}
