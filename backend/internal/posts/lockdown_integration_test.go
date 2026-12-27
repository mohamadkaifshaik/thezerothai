//go:build integration

package posts

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestIntegration_SetPostLockdownCap(t *testing.T) {
	ctx := context.Background()
	r := NewFirestoreRepo(newTestClient(t))
	id := func(n int) string { return fmt.Sprintf("88%017d", n) }
	seed := func(n int, until time.Time) {
		t.Helper()
		doc := map[string]any{"authorId": "a", "kind": "POST", "text": "t"}
		if !until.IsZero() {
			doc["lockdown"], doc["lockdownExpiresAt"] = true, until
		}
		if _, err := r.ref(id(n)).Set(ctx, doc); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _ = r.ref(id(n)).Delete(context.Background()) })
	}
	now := time.Now()
	later := now.Add(time.Hour)
	// One short of the cap, and a full cap's worth that ran out.
	for n := range MaxLockedPosts - 1 {
		seed(n, later)
		seed(100+n, now.Add(-time.Minute))
	}
	seed(200, time.Time{})
	seed(201, time.Time{})

	if err := r.SetPostLockdown(ctx, id(200), true, "r", later); err != nil {
		t.Fatalf("a lockdown below the cap: %v", err)
	}
	var ae *apierr.Error
	if err := r.SetPostLockdown(ctx, id(201), true, "r", later); !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition {
		t.Fatalf("a lockdown over the cap: %v", err)
	}
	if err := r.SetPostLockdown(ctx, id(200), true, "longer", later.Add(time.Hour)); err != nil {
		t.Fatalf("a locked post locked again at the cap: %v", err)
	}
	if err := r.SetPostLockdown(ctx, id(200), false, "", time.Time{}); err != nil {
		t.Fatal(err)
	}
	if err := r.SetPostLockdown(ctx, id(201), true, "r", later); err != nil {
		t.Fatalf("a lockdown once another was lifted: %v", err)
	}

	for _, locked := range []bool{false, true} {
		if err := r.SetPostLockdown(ctx, id(201), false, "", time.Time{}); err != nil {
			t.Fatal(err)
		}
		if err := r.SetPostLockdown(ctx, id(999), locked, "r", later); !errors.Is(err, ErrNotFound) {
			t.Fatalf("no such post (locked=%v): %v", locked, err)
		}
	}
	gone, cancel := context.WithCancel(ctx)
	cancel()
	if err := r.SetPostLockdown(gone, id(201), true, "r", later); err == nil {
		t.Fatal("a count that failed locked the post")
	}
}

// Two lockdowns that arrive together cannot both take the last place.
func TestIntegration_SetPostLockdownCapHoldsUnderRace(t *testing.T) {
	c := newTestClient(t)
	r := NewFirestoreRepo(c)
	ctx := context.Background()
	later := time.Now().Add(time.Hour)
	id := func(n int) string { return fmt.Sprintf("89%017d", n) }
	for i := range MaxLockedPosts + 5 {
		doc := map[string]any{"authorId": "a"}
		if i < MaxLockedPosts-1 {
			doc["lockdown"], doc["lockdownExpiresAt"] = true, later
		}
		ref := c.Collection(postsCollection).Doc(id(i + 1))
		if _, err := ref.Set(ctx, doc); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _, _ = ref.Delete(context.Background()) })
	}
	var wg sync.WaitGroup
	var locked atomic.Int64
	for i := MaxLockedPosts; i < MaxLockedPosts+5; i++ {
		wg.Go(func() {
			if err := r.SetPostLockdown(ctx, id(i+1), true, "r", later); err == nil {
				locked.Add(1)
			}
		})
	}
	wg.Wait()
	if locked.Load() != 1 {
		t.Fatalf("%d lockdowns took the one place left", locked.Load())
	}
}
