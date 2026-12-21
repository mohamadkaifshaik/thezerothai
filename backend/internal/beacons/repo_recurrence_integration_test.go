//go:build integration

package beacons

import (
	"context"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
)

// readingPrecheck reads a document inside the transaction, as the service's eligibility check does. The Go client
// refuses any transactional read after a write, so this fails the create if Create writes before its prechecks.
func (e *repoEnv) readingPrecheck(calls *int) func(context.Context, *firestore.Transaction, string, string, string) error {
	return func(ctx context.Context, tx *firestore.Transaction, cid, organiser, target string) error {
		*calls++
		if _, err := tx.Get(e.client.Collection("users").Doc(target)); err != nil && status.Code(err) != codes.NotFound {
			return err
		}
		return nil
	}
}

func (e *repoEnv) createRecurring(uid, key, previousID string, b Beacon, precheck func(context.Context, *firestore.Transaction, string, string, string) error) (CreateResult, error) {
	return e.repo.Create(context.Background(), CreateParams{
		previousID: previousID, precheck: precheck,
		UID: uid, ID: e.node.Generate(), IdemKey: idempotency.Key(uid, rpcCreateBeacon, key),
		RequestHash: idempotency.HashRequest("title=" + b.Title + "|start=" + b.StartAt.String()), Beacon: b, MaxOpenPerUser: 50,
	})
}

func TestRepo_CreateRecurringReadsBeforeWriting(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	// e.now is a Friday at 12:00 UTC; the series runs every Friday at 12:00.
	schedule := &Recurrence{Frequency: RecurrenceWeekly, DayOfWeek: int(e.now.Weekday()), TimeUTC: e.now.Format("15:04")}
	first := e.beaconAt("org-1", itCommunity, e.now.Add(7*24*time.Hour))
	first.Recurrence = schedule
	calls := 0
	res, err := e.createRecurring("org-1", itKeyA, "", first, e.readingPrecheck(&calls))
	if err != nil {
		t.Fatalf("recurring Create: %v", err)
	}
	if res.Outcome != Written || calls != 1 {
		t.Fatalf("recurring Create = %+v with %d prechecks, want Written after 1", res, calls)
	}
	var stored beaconDoc
	snap, err := e.client.Collection(beaconsCollection).Doc(res.Beacon.ID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if err := snap.DataTo(&stored); err != nil {
		t.Fatal(err)
	}
	if stored.SeriesID != res.Beacon.ID || stored.Recurrence == nil || !stored.RecurrenceDue.Equal(first.EndAt) {
		t.Fatalf("stored series = %q %+v due %v", stored.SeriesID, stored.Recurrence, stored.RecurrenceDue)
	}

	// The next occurrence reads the previous one (owner-checked) and clears its recurrenceDue in the same commit.
	e.setField(t, res.Beacon.ID, firestore.Update{Path: "recurrenceDue", Value: e.now.Add(-time.Minute)})
	next := e.beaconAt("org-1", itCommunity, e.now.Add(14*24*time.Hour))
	next.Recurrence = schedule
	again, err := e.createRecurring("org-1", itKeyB, res.Beacon.ID, next, e.readingPrecheck(&calls))
	if err != nil {
		t.Fatalf("next occurrence Create: %v", err)
	}
	if again.Outcome != Written || calls != 2 {
		t.Fatalf("next occurrence = %+v with %d prechecks, want Written after 2", again, calls)
	}
	prev, err := e.client.Collection(beaconsCollection).Doc(res.Beacon.ID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := prev.Data()["recurrenceDue"]; ok {
		t.Fatal("previous occurrence still has recurrenceDue")
	}
	nextSnap, err := e.client.Collection(beaconsCollection).Doc(again.Beacon.ID).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if nextSnap.Data()["seriesId"] != res.Beacon.ID {
		t.Fatalf("next occurrence seriesId = %v, want %s", nextSnap.Data()["seriesId"], res.Beacon.ID)
	}
}
