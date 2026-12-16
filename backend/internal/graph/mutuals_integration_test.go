//go:build integration

package graph_test

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// TestListMutuals_Integration runs the real `followeeId == X AND followerId in [...]` query on the emulator: own
// mutuals, someone else's "followed by people you follow", and paging to the end.
func TestListMutuals_Integration(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	for _, u := range []string{"mme", "mtgt", "mfa", "mfb", "mfc", "mfd"} {
		mustCreateProfile(t, w.identity, u, u)
	}
	base := time.Now().Add(-72 * time.Hour)
	// mme follows mfa, mfb, mfc, mtgt (in that order).
	for i, u := range []string{"mfa", "mfb", "mfc", "mtgt"} {
		seedFollow(t, w, "mme", u, base.Add(time.Duration(i)*time.Minute))
	}
	// mfa and mfc follow mtgt; mfd (not followed by mme) follows mtgt too.
	for _, u := range []string{"mfa", "mfc", "mfd"} {
		seedFollow(t, w, u, "mtgt", base.Add(time.Hour))
	}
	// mfb and mfc follow mme back: mme's own mutuals.
	for _, u := range []string{"mfb", "mfc"} {
		seedFollow(t, w, u, "mme", base.Add(2*time.Hour))
	}

	page, err := w.graph.ListMutuals(ctx, "mme", "mtgt", 1, "")
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for {
		for _, it := range page.Items {
			got = append(got, it.User.UserID)
		}
		if page.NextPageToken == "" {
			break
		}
		if page, err = w.graph.ListMutuals(ctx, "mme", "mtgt", 1, page.NextPageToken); err != nil {
			t.Fatal(err)
		}
	}
	if fmt.Sprint(got) != "[mfc mfa]" {
		t.Fatalf("followed by people you follow = %v, want [mfc mfa]", got)
	}

	own, err := w.graph.ListMutuals(ctx, "mme", "mme", 20, "")
	if err != nil {
		t.Fatal(err)
	}
	got = got[:0]
	for _, it := range own.Items {
		got = append(got, it.User.UserID)
	}
	if fmt.Sprint(got) != "[mfc mfb]" || own.NextPageToken != "" {
		t.Fatalf("own mutuals = %v token=%q, want [mfc mfb]", got, own.NextPageToken)
	}
}

// TestListBlockedUsers_Integration_MutualBlockIsUnblockable: A and B block each other. A's Blocked list used to omit B
// (no way to unblock); now B is an unavailable row, and Unblock works from it.
func TestListBlockedUsers_Integration_MutualBlockIsUnblockable(t *testing.T) {
	w := newWired(t)
	ctx := context.Background()
	mustCreateProfile(t, w.identity, "mba", "mba")
	mustCreateProfile(t, w.identity, "mbb", "mbb")
	if _, err := w.graph.Block(ctx, "mba", key1, "mbb"); err != nil {
		t.Fatal(err)
	}
	if _, err := w.graph.Block(ctx, "mbb", key1, "mba"); err != nil {
		t.Fatal(err)
	}
	page, err := w.graph.ListBlockedUsers(ctx, "mba", 20, "")
	if err != nil {
		t.Fatal(err)
	}
	if len(page.Items) != 1 || page.Items[0].User.UserID != "mbb" || !page.Items[0].Unavailable {
		t.Fatalf("blocked list = %+v, want mbb as an unavailable row", page.Items)
	}
	if p := page.Items[0].User; p.Handle != "" || p.DisplayName != "" {
		t.Fatalf("unavailable row leaks profile: %+v", p)
	}
	rel, err := w.graph.Unblock(ctx, "mba", key2, "mbb")
	if err != nil || rel.Blocking {
		t.Fatalf("Unblock from the unavailable row: rel=%+v err=%v", rel, err)
	}
}
