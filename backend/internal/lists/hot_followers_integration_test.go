//go:build integration

package lists

import (
	"context"
	"testing"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/hotcount"
)

func TestHotListFollowers_Integration(t *testing.T) {
	e := newFollowEnv(t)
	ctx := context.Background()
	e.repo.SetHotFollowers(hotcount.New(e.client, FollowersFamily, 1))
	id := e.publicList(t)
	for _, uid := range []string{feViewer, feViewer2, "stranger"} {
		if _, err := e.svc.FollowList(ctx, uid, fk(), id); err != nil {
			t.Fatal(err)
		}
	}
	if err := e.svc.UnfollowList(ctx, feViewer, fk(), id); err != nil {
		t.Fatal(err)
	}
	if n := e.stored(t, id); n != 1 {
		t.Fatalf("stored = %d, want only the first follow on the list document", n)
	}
	// What is pending counts as stored: no drift.
	if rc, err := e.repo.RecountFollowers(ctx, id, true); err != nil || !rc.InStep() || rc.Written || rc.Stored != 2 {
		t.Fatalf("recount = %+v, %v; want in step at 2 and nothing written", rc, err)
	}
	// Real drift is repaired once: the fold after it finds nothing to add.
	if _, err := e.repo.ref(id).Set(ctx, map[string]any{"followerCount": 40}, firestore.MergeAll); err != nil {
		t.Fatal(err)
	}
	if rc, err := e.repo.RecountFollowers(ctx, id, true); err != nil || !rc.Written || rc.Counted != 2 {
		t.Fatalf("repair = %+v, %v", rc, err)
	}
	if _, err := hotcount.Fold(ctx, e.client, FollowersFamily); err != nil {
		t.Fatal(err)
	}
	if n := e.stored(t, id); n != 2 || e.markersFor(t, id) != 2 {
		t.Fatalf("stored = %d after the repair and a fold, want 2", n)
	}
}
