//go:build integration

package graph_test

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/graph"
)

// The dates of a person's blocks and mutes are written, kept on a replay and taken away with the entry: by the person,
// by the clean-up of a deleted account and by that account's own purge.
func TestBlockAndMuteDates_Integration(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	mustCreateProfile(t, w.identity, "uid-c", "userc")
	dates := func(field string) map[string]time.Time {
		t.Helper()
		snap, err := w.client.Doc("graph/uid-a").Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		var d struct {
			BlockedSince map[string]time.Time `firestore:"blockedSince"`
			MutedSince   map[string]time.Time `firestore:"mutedSince"`
		}
		if err := snap.DataTo(&d); err != nil {
			t.Fatal(err)
		}
		if field == "blocked" {
			return d.BlockedSince
		}
		return d.MutedSince
	}
	block := func(u, key string) {
		t.Helper()
		if _, err := w.graph.Block(ctx, "uid-a", key, u); err != nil {
			t.Fatal(err)
		}
	}
	mute := func(u, key string) {
		t.Helper()
		if _, err := w.graph.Mute(ctx, "uid-a", key, u); err != nil {
			t.Fatal(err)
		}
	}

	block("uid-b", key1)
	mute("uid-b", key1)
	block("uid-c", key2)
	first := dates("blocked")["uid-b"]
	if first.IsZero() || dates("muted")["uid-b"].IsZero() {
		t.Fatalf("dates = %v and %v", dates("blocked"), dates("muted"))
	}
	block("uid-b", key3)
	if got := dates("blocked")["uid-b"]; !got.Equal(first) {
		t.Errorf("a replay moved the date: %v -> %v", first, got)
	}
	page, err := w.graph.ListBlockedUsers(ctx, "uid-a", 20, "")
	if err != nil || len(page.Items) != 2 || !page.Items[1].Since.Equal(first) {
		t.Fatalf("page = %+v, %v", page, err)
	}

	if _, err := w.graph.Unblock(ctx, "uid-a", "aaaaaaaaaaaaaaaa", "uid-b"); err != nil {
		t.Fatal(err)
	}
	if _, err := w.graph.Unmute(ctx, "uid-a", "bbbbbbbbbbbbbbbb", "uid-b"); err != nil {
		t.Fatal(err)
	}
	if d := dates("blocked"); len(d) != 1 || len(dates("muted")) != 0 {
		t.Errorf("after undoing: %v and %v", d, dates("muted"))
	}

	// uid-c deletes the account: its own purge takes it out of the block list, the clean-up out of the mute list.
	mute("uid-c", "cccccccccccccccc")
	seedUserField(t, w, "uid-c", "status", "DELETING")
	w.SkipInvariantSweep("uid-c is purged")
	purgeToCompletion(t, w.graph.repo, "uid-c", graph.Checkpoint{})
	if d := dates("blocked"); len(d) != 0 {
		t.Errorf("after the purge: %v", d)
	}
	if err := w.graph.repo.RemoveOwnArrayEntries(ctx, "uid-a", "muted", []string{"uid-c"}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if d := dates("muted"); len(d) != 0 {
		t.Errorf("after the clean-up: %v", d)
	}
}
