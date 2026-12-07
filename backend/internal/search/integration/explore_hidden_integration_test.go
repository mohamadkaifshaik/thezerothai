//go:build integration

package integration

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/search"
)

// TestHiddenStore_AddTwiceKeepsFirstNewestOrdered runs the Firestore HiddenStore over the emulator: Add is idempotent and
// keeps the first createdAt, Newest is createdAt descending and honours n, and every document carries expireAt = createdAt + 90 days.
func TestHiddenStore_AddTwiceKeepsFirstNewestOrdered(t *testing.T) {
	client := newClient(t)
	ctx := context.Background()
	store := search.NewFirestoreHiddenStore(client)
	t1 := base
	t2 := base.Add(time.Hour)
	t3 := base.Add(2 * time.Hour)

	for _, h := range []search.HiddenPost{
		{PostID: pid(1), AuthorID: "a", CreatedAt: t1},
		{PostID: pid(2), AuthorID: "b", CreatedAt: t3},
		{PostID: pid(3), AuthorID: "c", CreatedAt: t2},
		{PostID: pid(1), AuthorID: "a", CreatedAt: t3.Add(time.Hour)}, // repeat: no error, the first createdAt stays
	} {
		if err := store.Add(ctx, "u", h); err != nil {
			t.Fatalf("Add %s: %v", h.PostID, err)
		}
	}

	got, err := store.Newest(ctx, "u", 10)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{pid(2), pid(3), pid(1)}
	if len(got) != len(want) {
		t.Fatalf("Newest = %+v, want %d records", got, len(want))
	}
	for i, id := range want {
		if got[i].PostID != id {
			t.Fatalf("order = %v, want %v", got, want)
		}
	}
	if !got[2].CreatedAt.Equal(t1) || got[2].AuthorID != "a" {
		t.Fatalf("repeat Add changed the record: %+v, want createdAt %v", got[2], t1)
	}
	if two, err := store.Newest(ctx, "u", 2); err != nil || len(two) != 2 {
		t.Fatalf("Newest(2) = %d records, err %v", len(two), err)
	}
	if other, err := store.Newest(ctx, "other", 10); err != nil || len(other) != 0 {
		t.Fatalf("another uid sees %d records, err %v", len(other), err)
	}

	snap, err := client.Collection("users").Doc("u").Collection("exploreHidden").Doc(pid(1)).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	exp, ok := snap.Data()["expireAt"].(time.Time)
	if !ok || !exp.Equal(t1.Add(90*24*time.Hour)) {
		t.Fatalf("expireAt = %v, want createdAt + 90d (%v)", snap.Data()["expireAt"], t1.Add(90*24*time.Hour))
	}
}
