//go:build integration

package posts

import (
	"context"
	"fmt"
	"math/rand/v2"
	"testing"
	"time"
)

// TestDeleteOwn_Integration_WritesRemovalEntry: an author deleting their own post writes a REMOVED postRemovals entry
// scoped to them in the same batch, so followers' refreshing timelines drop the card; a delete of a post that is
// already gone writes nothing (the failed Exists precondition fails the whole batch).
func TestDeleteOwn_Integration_WritesRemovalEntry(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	r := NewFirestoreRepo(client)
	r.SetWriters(WriteDeps{Counters: countersStub{client}})
	uid := fmt.Sprintf("delete-log-%d", rand.Int64())
	if _, err := client.Collection("users").Doc(uid).Set(ctx, map[string]any{"postsCount": 2}); err != nil {
		t.Fatal(err)
	}
	id := fmt.Sprintf("%019d", 5_000_000+rand.IntN(1_000_000))
	if _, err := r.ref(id).Set(ctx, map[string]any{"authorId": uid, "kind": "POST", "text": "t", "createdAt": time.Now().UTC()}); err != nil {
		t.Fatal(err)
	}
	if st, _, ok := storedRemoval(t, r, id); ok {
		t.Fatalf("entry before the delete: %q", st)
	}

	if ok, err := r.DeleteOwn(ctx, id, uid); err != nil || !ok {
		t.Fatalf("DeleteOwn = %v, %v", ok, err)
	}
	st, at, ok := storedRemoval(t, r, id)
	if !ok || st != RemovalRemoved || at.IsZero() {
		t.Fatalf("after delete: state=%q at=%v ok=%v, want REMOVED", st, at, ok)
	}
	got, err := r.Window(ctx, []string{uid}, at.Add(-time.Minute), at.Add(time.Minute), RemovalMaxIDs)
	if err != nil || len(got) != 1 || got[0].PostID != id || got[0].AuthorID != uid {
		t.Fatalf("Window for the author = %+v, %v, want the deleted post scoped to %s", got, err, uid)
	}

	// A second delete of the gone post is a no-op and does not move the entry.
	if ok, err := r.DeleteOwn(ctx, id, uid); err != nil || ok {
		t.Fatalf("second DeleteOwn = %v, %v, want false, nil", ok, err)
	}
	if _, at2, _ := storedRemoval(t, r, id); !at2.Equal(at) {
		t.Fatalf("a no-op delete moved createdAt %v -> %v", at, at2)
	}
}
