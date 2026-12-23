//go:build integration

package beacons

import (
	"context"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
)

func (e *repoEnv) hosted(t *testing.T, uid string, want int64) {
	t.Helper()
	got, err := e.repo.HostedCount(context.Background(), uid)
	if err != nil {
		t.Fatal(err)
	}
	if got != want {
		t.Fatalf("hosted number = %d, want %d", got, want)
	}
}

// TestRepo_HostedNumberFollowsThePlan: the number moves with every write that makes a plan count or stop counting, once.
func TestRepo_HostedNumberFollowsThePlan(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const uid = "host"
	soon := e.now.Add(time.Hour)
	key := func(rpc, k string) string { return idempotency.Key(uid, rpc, k) }

	e.hosted(t, uid, 0)
	public := e.create(t, uid, "hosted-key-aaaaaaaa", e.beaconAt(uid, "", soon)).Beacon
	e.hosted(t, uid, 1)
	if res := e.create(t, uid, "hosted-key-aaaaaaaa", e.beaconAt(uid, "", soon)); res.Outcome != Replayed {
		t.Fatalf("outcome = %v", res.Outcome)
	}
	e.hosted(t, uid, 1) // a retry is not a second plan

	community := e.create(t, uid, "hosted-key-bbbbbbbb", e.beaconAt(uid, itCommunity, soon)).Beacon
	e.hosted(t, uid, 1)

	// A new title moves nothing; a community plan made public joins.
	title, everyone := "Tea", ""
	update := func(id, k string, p UpdateParams) {
		t.Helper()
		p.UID, p.BeaconID, p.Now, p.MaxEditRows = uid, id, e.now, 200
		p.IdemKey, p.RequestHash = key(rpcUpdateBeacon, k), idempotency.HashRequest(k)
		if _, err := e.repo.Update(ctx, p); err != nil {
			t.Fatal(err)
		}
	}
	update(public.ID, "hosted-key-cccccccc", UpdateParams{Title: &title})
	e.hosted(t, uid, 1)
	update(community.ID, "hosted-key-dddddddd", UpdateParams{AudienceCommunityID: &everyone})
	e.hosted(t, uid, 2)

	// Hidden leaves, restored joins again, a repeat is nothing.
	for _, step := range []struct {
		hidden bool
		want   int64
	}{{true, 1}, {true, 1}, {false, 2}, {false, 2}} {
		if _, err := e.repo.SetHidden(ctx, public.ID, step.hidden, e.now); err != nil {
			t.Fatal(err)
		}
		e.hosted(t, uid, step.want)
	}

	cancel := func(id, k string) {
		t.Helper()
		if _, err := e.repo.Cancel(ctx, CancelParams{UID: uid, BeaconID: id, Now: e.now, IdemKey: key(rpcCancelBeacon, k), RequestHash: idempotency.HashRequest(k)}); err != nil {
			t.Fatal(err)
		}
	}
	cancel(public.ID, "hosted-key-eeeeeeee")
	e.hosted(t, uid, 1)
	cancel(public.ID, "hosted-key-ffffffff") // already cancelled
	e.hosted(t, uid, 1)

	// A plan from before the number existed was never in it: cancelling it takes nothing away.
	old := e.create(t, uid, "hosted-key-gggggggg", e.beaconAt(uid, "", soon)).Beacon
	e.setField(t, old.ID, firestore.Update{Path: "counted", Value: firestore.Delete})
	if _, err := e.repo.hostedRef(uid).Set(ctx, map[string]any{"hosted": 1}); err != nil {
		t.Fatal(err)
	}
	cancel(old.ID, "hosted-key-hhhhhhhh")
	e.hosted(t, uid, 1)
}

func TestRepo_ListHosted(t *testing.T) {
	e := newRepoEnv(t)
	const uid = "host"
	at := func(i int, start time.Time) string {
		t.Helper()
		return e.create(t, uid, fmt.Sprintf("list-hosted-key-%04d", i), e.beaconAt(uid, "", start)).Beacon.ID
	}
	first, second := at(1, e.now.Add(time.Hour)), at(2, e.now.Add(2*time.Hour))
	running := at(3, e.now.Add(-10*time.Minute)) // started, not over
	var past []string
	for i := range hostedPastMax + 5 {
		past = append(past, at(100+i, e.now.Add(-time.Duration(i+1)*time.Hour)))
	}
	at(4, e.now.Add(-ExpireAfterStart-time.Hour)) // due for deletion
	e.create(t, "someone-else", "list-hosted-key-else", e.beaconAt("someone-else", "", e.now.Add(time.Hour)))

	ids := func(past bool) []string {
		t.Helper()
		rows, err := e.repo.ListHosted(context.Background(), HostedQuery{UID: uid, Now: e.now, Past: past})
		if err != nil {
			t.Fatal(err)
		}
		out := make([]string, 0, len(rows))
		for _, b := range rows {
			out = append(out, b.ID)
		}
		return out
	}
	if got, want := fmt.Sprint(ids(false)), fmt.Sprint([]string{running, first, second}); got != want {
		t.Errorf("upcoming = %s, want %s", got, want)
	}
	got := ids(true)
	if len(got) > hostedPastMax || len(got) < hostedPastMax/2 {
		t.Fatalf("past = %d plans", len(got))
	}
	if fmt.Sprint(got) != fmt.Sprint(past[:len(got)]) {
		t.Errorf("past = %v, want the newest first", got)
	}
}

func TestPurge_DeletesTheHostedNumber(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const uid = "host"
	e.create(t, uid, "hosted-key-aaaaaaaa", e.beaconAt(uid, "", e.now.Add(time.Hour)))
	eraser := NewEraser(e.repo)
	var cp Checkpoint
	for done := false; !done; {
		var err error
		if cp, done, err = eraser.PurgeUser(ctx, uid, cp); err != nil {
			t.Fatal(err)
		}
	}
	if snap, err := e.repo.hostedRef(uid).Get(ctx); snap.Exists() {
		t.Fatalf("the number is still there (%v)", err)
	}
}
