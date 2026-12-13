package graph

import (
	"context"
	"testing"
	"time"
)

func TestServiceSnapshots_BatchesMissesAndCaches(t *testing.T) {
	repo := &fakeRepo{
		snapshots: map[string]Snapshot{
			"u1": {Blocked: map[string]bool{"x": true}},
			"u2": {BlockedBy: map[string]bool{"y": true}},
			"u3": {Following: map[string]bool{"z": true}},
		},
	}
	svc := New(Deps{Repo: repo, Cache: NewCache(time.Minute)})
	ctx := context.Background()

	// Warm u1 via single Snapshot.
	if _, err := svc.Snapshot(ctx, "u1"); err != nil {
		t.Fatal(err)
	}
	if repo.calls != 1 {
		t.Fatalf("calls = %d, want 1", repo.calls)
	}

	// Batched Snapshots for u1 (cached), u2, u3, and duplicate u2: only u2 and u3 hit repo.GetSnapshots once.
	got, err := svc.Snapshots(ctx, []string{"u1", "u2", "u3", "u2", ""})
	if err != nil {
		t.Fatal(err)
	}
	if repo.batchCalls != 1 || len(repo.batchUIDs[0]) != 2 {
		t.Fatalf("batchCalls=%d batchUIDs=%v, want 1 batch of 2 misses", repo.batchCalls, repo.batchUIDs)
	}
	if !got["u1"].Blocked["x"] || !got["u2"].BlockedBy["y"] || !got["u3"].Following["z"] {
		t.Fatalf("unexpected snapshots: %+v", got)
	}

	// Second call hits cache entirely (0 new repo calls).
	if _, err := svc.Snapshots(ctx, []string{"u1", "u2", "u3"}); err != nil {
		t.Fatal(err)
	}
	if repo.batchCalls != 1 || repo.calls != 1 {
		t.Fatalf("expected full cache hit: calls=%d batchCalls=%d", repo.calls, repo.batchCalls)
	}
}
