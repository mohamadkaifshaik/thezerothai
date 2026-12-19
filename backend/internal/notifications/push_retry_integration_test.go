//go:build integration

package notifications

import (
	"context"
	"testing"
	"time"
)

// TestFirestoreRepo_PushPending (P1-2): the marker is absent on a fresh row, set and cleared by one field update, and
// a missing row is false / a no-op.
func TestFirestoreRepo_PushPending(t *testing.T) {
	ctx := context.Background()
	r := NewFirestoreRepo(newTestClient(t))
	at := time.Date(2026, 12, 17, 9, 0, 0, 0, time.UTC)
	n := row("follow_alice", TypeFollow, "alice", at)
	n.PostID = ""
	if _, err := r.Create(ctx, "bob", n); err != nil {
		t.Fatal(err)
	}
	check := func(want bool) {
		t.Helper()
		got, err := r.PushPending(ctx, "bob", "follow_alice")
		if err != nil || got != want {
			t.Fatalf("PushPending = %v, %v; want %v", got, err, want)
		}
	}
	check(false)
	mustNoErr(t, r.SetPushPending(ctx, "bob", "follow_alice", true))
	check(true)
	// The row still lists normally with the marker on it.
	rows, err := r.List(ctx, "bob", ListQuery{Limit: 5})
	if err != nil || len(rows) != 1 {
		t.Fatalf("List = %v, %v", rows, err)
	}
	mustNoErr(t, r.SetPushPending(ctx, "bob", "follow_alice", false))
	check(false)
	if got, err := r.PushPending(ctx, "bob", "missing"); err != nil || got {
		t.Fatalf("missing row: %v, %v", got, err)
	}
	mustNoErr(t, r.SetPushPending(ctx, "bob", "missing", true))
	if got, _ := r.PushPending(ctx, "bob", "missing"); got {
		t.Fatal("SetPushPending must not create a row")
	}
}
