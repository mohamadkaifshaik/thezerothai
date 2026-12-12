//go:build integration

package beacons

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

// TestRepo_BackfillMembershipTTL (audit P1-1): rows without expireAt get their beacon's, a row whose beacon is gone gets
// now (the TTL then removes it), a stamped row is left alone, pages resume through the cursor and a dry run writes
// nothing.
func TestRepo_BackfillMembershipTTL(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	b := e.create(t, "org-bf", itKeyA, e.beaconAt("org-bf", "", e.now.Add(time.Hour))).Beacon
	mem := func(uid, id string) *firestore.DocumentRef {
		return e.client.Collection(usersCollection).Doc(uid).Collection(membershipsSubcollection).Doc(id)
	}
	// A pre-field organiser row (drop the field the create wrote), a pre-field requester row on the same beacon, and a
	// dangling row whose beacon was purged.
	if _, err := mem("org-bf", b.ID).Update(ctx, []firestore.Update{{Path: "expireAt", Value: firestore.Delete}}); err != nil {
		t.Fatal(err)
	}
	if _, err := mem("p-bf", b.ID).Set(ctx, map[string]any{"beaconId": b.ID, "role": RoleRequester, "state": PStateRequested}); err != nil {
		t.Fatal(err)
	}
	const gone = "0000000000000000777"
	if _, err := mem("p-bf", gone).Set(ctx, map[string]any{"beaconId": gone, "role": RoleParticipant, "state": PStateAccepted}); err != nil {
		t.Fatal(err)
	}
	stamped := e.now.Add(99 * time.Hour)
	if _, err := mem("q-bf", b.ID).Set(ctx, map[string]any{"beaconId": b.ID, "role": RoleRequester, "expireAt": stamped}); err != nil {
		t.Fatal(err)
	}

	dry, err := e.repo.BackfillMembershipTTL(ctx, "", 10, true, e.now)
	if err != nil || dry.Scanned != 4 || dry.Stamped != 2 || dry.Dangling != 1 || dry.Next != "" {
		t.Fatalf("dry run = %+v, %v, want 4 scanned, 2 stamped, 1 dangling, done", dry, err)
	}
	if s, _ := mem("p-bf", b.ID).Get(ctx); !needsTTL(s.Data()) {
		t.Fatal("dry run wrote")
	}

	var total MembershipBackfillPage
	after := ""
	for range 10 {
		p, err := e.repo.BackfillMembershipTTL(ctx, after, 2, false, e.now)
		if err != nil {
			t.Fatal(err)
		}
		total.Scanned += p.Scanned
		total.Stamped += p.Stamped
		total.Dangling += p.Dangling
		if after = p.Next; after == "" {
			break
		}
	}
	if total.Scanned != 4 || total.Stamped != 2 || total.Dangling != 1 {
		t.Fatalf("paged run = %+v, want 4 scanned, 2 stamped, 1 dangling", total)
	}
	for _, tc := range []struct {
		ref  *firestore.DocumentRef
		want time.Time
	}{
		{mem("org-bf", b.ID), b.ExpireAt},
		{mem("p-bf", b.ID), b.ExpireAt},
		{mem("p-bf", gone), e.now},
		{mem("q-bf", b.ID), stamped},
	} {
		s, err := tc.ref.Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if got, _ := s.Data()["expireAt"].(time.Time); !got.Equal(tc.want) {
			t.Errorf("%s expireAt = %v, want %v", tc.ref.Path, got, tc.want)
		}
	}
	again, err := e.repo.BackfillMembershipTTL(ctx, "", 10, false, e.now)
	if err != nil || again.Stamped != 0 || again.Dangling != 0 {
		t.Fatalf("rerun = %+v, %v, want nothing to stamp", again, err)
	}
}
