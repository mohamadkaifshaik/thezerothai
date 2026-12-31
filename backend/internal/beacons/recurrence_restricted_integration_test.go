//go:build integration

package beacons

import (
	"context"
	"errors"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

// createOnly is a Service that only creates plans, and records for whom.
type createOnly struct {
	Service
	organisers []string
}

func (c *createOnly) CreateBeacon(_ context.Context, uid string, _ CreateInput) (View, error) {
	c.organisers = append(c.organisers, uid)
	return View{}, nil
}

// A series goes on by itself, with no call of its organiser that the API could refuse, so the sweep asks for a moderation
// restriction. A restricted organiser's series waits and is not an error; one that cannot be checked waits and is.
func TestMaterializeDue_RestrictedOrganiserWaits(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	schedule := &Recurrence{Frequency: RecurrenceWeekly, DayOfWeek: int(e.now.Weekday()), TimeUTC: e.now.Format("15:04")}
	due := map[string]string{} // organiser -> plan id
	for i, uid := range []string{"org-free", "org-restricted", "org-unknown"} {
		b := e.beaconAt(uid, itCommunity, e.now.Add(7*24*time.Hour))
		b.Recurrence = schedule
		calls := 0
		res, err := e.createRecurring(uid, []string{itKeyA, itKeyB, itKeyA}[i], "", b, e.readingPrecheck(&calls))
		if err != nil {
			t.Fatalf("create the series of %s: %v", uid, err)
		}
		due[uid] = res.Beacon.ID
		e.setField(t, res.Beacon.ID, firestore.Update{Path: "recurrenceDue", Value: e.now.Add(-time.Minute)})
	}
	down := errors.New("restrictions unavailable")
	svc := &createOnly{}
	st := OccurrenceStore{Repo: e.repo, Service: svc, Flags: fakeFlags{on: map[string]bool{FlagName: true}}, OrganiserBlocked: func(_ context.Context, uid string) (bool, error) {
		switch uid {
		case "org-restricted":
			return true, nil
		case "org-unknown":
			return false, down
		}
		return false, nil
	}}

	n, err := st.MaterializeDue(ctx, e.now, RecurringSweepMax)
	if n != 1 || len(svc.organisers) != 1 || svc.organisers[0] != "org-free" {
		t.Errorf("created %d plans for %v, want one for org-free", n, svc.organisers)
	}
	if !errors.Is(err, down) {
		t.Errorf("err = %v, want the failed check of org-unknown", err)
	}
	for _, uid := range []string{"org-restricted", "org-unknown"} {
		snap, err := e.client.Collection(beaconsCollection).Doc(due[uid]).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		var d beaconDoc
		if err := snap.DataTo(&d); err != nil {
			t.Fatal(err)
		}
		if !d.RecurrenceDue.Equal(e.now.Add(12 * time.Hour)) {
			t.Errorf("%s: due %v, want it put off by 12 hours", uid, d.RecurrenceDue)
		}
	}

	svc.organisers, st.OrganiserBlocked = nil, nil
	if _, err := st.MaterializeDue(ctx, e.now, RecurringSweepMax); err == nil || len(svc.organisers) != 0 {
		t.Errorf("without a restriction check: err %v, plans for %v; want an error and none", err, svc.organisers)
	}
}

// One plan the sweep cannot read is put off and reported; the plans due after it still go on.
func TestMaterializeDue_UnreadablePlanDoesNotStopTheRest(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	schedule := &Recurrence{Frequency: RecurrenceWeekly, DayOfWeek: int(e.now.Weekday()), TimeUTC: e.now.Format("15:04")}
	ids := map[string]string{}
	for i, uid := range []string{"org-broken", "org-free"} { // the broken one is due first
		b := e.beaconAt(uid, itCommunity, e.now.Add(7*24*time.Hour))
		b.Recurrence = schedule
		calls := 0
		res, err := e.createRecurring(uid, []string{itKeyA, itKeyB}[i], "", b, e.readingPrecheck(&calls))
		if err != nil {
			t.Fatal(err)
		}
		ids[uid] = res.Beacon.ID
		e.setField(t, res.Beacon.ID, firestore.Update{Path: "recurrenceDue", Value: e.now.Add(time.Duration(i-10) * time.Minute)})
	}
	e.setField(t, ids["org-broken"], firestore.Update{Path: "openSpots", Value: "three"})
	svc := &createOnly{}
	st := OccurrenceStore{Repo: e.repo, Service: svc, Flags: fakeFlags{on: map[string]bool{FlagName: true}}, OrganiserBlocked: func(context.Context, string) (bool, error) { return false, nil }}

	n, err := st.MaterializeDue(ctx, e.now, RecurringSweepMax)
	if n != 1 || len(svc.organisers) != 1 || svc.organisers[0] != "org-free" {
		t.Errorf("created %d plans for %v, want one for org-free", n, svc.organisers)
	}
	if err == nil {
		t.Error("the unreadable plan was not reported")
	}
	snap, gerr := e.client.Collection(beaconsCollection).Doc(ids["org-broken"]).Get(ctx)
	if gerr != nil {
		t.Fatal(gerr)
	}
	if due, _ := snap.Data()["recurrenceDue"].(time.Time); !due.Equal(e.now.Add(12 * time.Hour)) {
		t.Errorf("due %v, want it put off by 12 hours", due)
	}
}
