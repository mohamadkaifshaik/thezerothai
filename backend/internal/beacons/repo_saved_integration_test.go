//go:build integration

package beacons

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
)

func (e *repoEnv) save(uid, key, id string, saved bool, end time.Time) error {
	return e.repo.SetSaved(context.Background(), SavedParams{
		UID: uid, BeaconID: id, Saved: saved, EndAt: end, Now: e.now,
		IdemKey: idempotency.Key(uid, rpcSetSaved, key), RequestHash: savedHash(id, saved),
	})
}

func (e *repoEnv) savedIDs(t *testing.T, uid string) map[string]time.Time {
	t.Helper()
	got, err := e.repo.Saved(context.Background(), uid)
	if err != nil {
		t.Fatal(err)
	}
	return got
}

func TestRepo_SavedPlans(t *testing.T) {
	e := newRepoEnv(t)
	const uid = "saver"
	end := e.now.Add(2 * time.Hour)
	id := func(n int) string { return fmt.Sprintf("%019d", n) }
	if got := e.savedIDs(t, uid); len(got) != 0 {
		t.Fatalf("a new list = %v", got)
	}
	for _, step := range []struct {
		key   string
		saved bool
		want  int
	}{
		{"saved-key-00000001", true, 1},
		{"saved-key-00000001", true, 1}, // a retry
		{"saved-key-00000002", true, 1}, // already saved
		{"saved-key-00000003", false, 0},
		{"saved-key-00000001", true, 0}, // a late retry of the first does not bring it back
		{"saved-key-00000004", false, 0},
	} {
		if err := e.save(uid, step.key, id(1), step.saved, end); err != nil {
			t.Fatalf("%+v: %v", step, err)
		}
		if got := len(e.savedIDs(t, uid)); got != step.want {
			t.Fatalf("%+v: %d saved", step, got)
		}
	}
	if err := e.save(uid, "saved-key-00000001", id(2), true, end); !errors.Is(err, ErrKeyReused) {
		t.Errorf("the key of another plan: %v", err)
	}
}

func TestRepo_SavedPlansLimit(t *testing.T) {
	e := newRepoEnv(t)
	const uid = "saver"
	id := func(n int) string { return fmt.Sprintf("%019d", n) }
	plans := map[string]time.Time{id(0): e.now.Add(-ExpireAfterStart - time.Hour)}
	for n := 1; n < savedMax; n++ {
		plans[id(n)] = e.now.Add(time.Hour)
	}
	if _, err := e.repo.savedRef(uid).Set(context.Background(), savedPlans{Plans: plans}); err != nil {
		t.Fatal(err)
	}
	end := e.now.Add(time.Hour)
	// The one that ended long ago makes room, once.
	if err := e.save(uid, "saved-key-00000001", id(500), true, end); err != nil {
		t.Fatal(err)
	}
	if got := e.savedIDs(t, uid); len(got) != savedMax || !got[id(0)].IsZero() {
		t.Fatalf("%d saved, the old one %v", len(got), got[id(0)])
	}
	if err := e.save(uid, "saved-key-00000002", id(501), true, end); !errors.Is(err, ErrSavedLimit) {
		t.Fatalf("one too many: %v", err)
	}
	if err := e.save(uid, "saved-key-00000003", id(500), true, end); err != nil {
		t.Fatalf("one already there, at the limit: %v", err)
	}
	if err := e.save(uid, "saved-key-00000004", id(500), false, end); err != nil {
		t.Fatal(err)
	}
}

func TestSavedPlans_ExportAndPurge(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	const uid = "saver"
	for n := range 2 {
		if err := e.save(uid, fmt.Sprintf("saved-key-%08d", n), fmt.Sprintf("%019d", 2-n), true, e.now.Add(time.Hour)); err != nil {
			t.Fatal(err)
		}
	}
	var buf bytes.Buffer
	if err := NewExporter(e.repo).ExportUser(ctx, uid, &buf); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(buf.String(), `"savedPlans":["0000000000000000001","0000000000000000002"]`) {
		t.Fatalf("export = %s", buf.String())
	}
	eraser := NewEraser(e.repo)
	var cp Checkpoint
	for done := false; !done; {
		var err error
		if cp, done, err = eraser.PurgeUser(ctx, uid, cp); err != nil {
			t.Fatal(err)
		}
	}
	if snap, _ := e.repo.savedRef(uid).Get(ctx); snap.Exists() {
		t.Fatal("the list is still there")
	}
}
