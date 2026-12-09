//go:build integration

package ratelimit

import (
	"context"
	"fmt"
	"math/rand/v2"
	"os"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func sharedTestClient(t *testing.T) *firestore.Client {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int64()))
	if err != nil {
		t.Fatalf("firestore.NewClient: %v", err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return client
}

// TestFirestoreCounter_Integration: concurrent "instances" (own in-memory caps) on one Firestore counter admit the limit
// in all, a refusal writes nothing, and a release gives units back without going below 0.
func TestFirestoreCounter_Integration(t *testing.T) {
	client := sharedTestClient(t)
	counter := NewFirestoreCounter(client)
	ctx := context.Background()

	const limit, instances, callsEach = 5, 4, 5
	var admitted atomic.Int64
	var wg sync.WaitGroup
	for range instances {
		c := NewDailyCap(limit).WithShared(counter, "it_daily")
		wg.Add(1)
		go func() {
			defer wg.Done()
			for range callsEach {
				if c.AllowCtx(ctx, "uid-1") {
					admitted.Add(1)
				}
			}
		}()
	}
	wg.Wait()
	// Never more than the limit. Fewer is allowed: two calls that cross the limit at the same moment can both be
	// refused (see FirestoreCounter), so a parallel burst can end a unit or two short.
	got := admitted.Load()
	if got < 1 || got > limit {
		t.Fatalf("%d instances admitted %d calls, want 1..%d", instances, got, limit)
	}
	// One caller at a time has no boundary race: it fills the counter to exactly the limit, then is refused.
	c := NewDailyCap(limit).WithShared(counter, "it_daily")
	for c.AllowCtx(ctx, "uid-1") {
		got++
		if got > limit {
			t.Fatalf("admitted %d calls in all, want %d", got, limit)
		}
	}
	if got != limit {
		t.Fatalf("admitted %d calls in all, want %d", got, limit)
	}

	id := c.sharedID("uid-1", c.now())
	snap, err := client.Collection(SharedCapsCollection).Doc(id).Get(ctx)
	if err != nil {
		t.Fatalf("read counter: %v", err)
	}
	if n := countOf(snap); n != limit {
		t.Fatalf("stored n = %d, want %d", n, limit)
	}
	if _, err := snap.DataAt("expireAt"); err != nil {
		t.Fatal("counter has no expireAt for the TTL policy")
	}

	if err := counter.Release(ctx, id, 2); err != nil {
		t.Fatalf("release: %v", err)
	}
	if ok, err := counter.Reserve(ctx, id, 3, limit, time.Now().Add(time.Hour)); err != nil || ok {
		t.Fatalf("reserve 3 with 2 free: ok=%v err=%v, want refused", ok, err)
	}
	if ok, err := counter.Reserve(ctx, id, 2, limit, time.Now().Add(time.Hour)); err != nil || !ok {
		t.Fatalf("reserve 2 with 2 free: ok=%v err=%v", ok, err)
	}
	if err := counter.Release(ctx, id, 50); err != nil {
		t.Fatalf("release past 0: %v", err)
	}
	snap, _ = client.Collection(SharedCapsCollection).Doc(id).Get(ctx)
	if n := countOf(snap); n != 0 {
		t.Fatalf("n after over-release = %d, want 0", n)
	}
	// Releasing a counter that does not exist is a no-op, not an error.
	if err := counter.Release(ctx, "missing_2026-01-01_x", 1); err != nil {
		t.Fatalf("release of a missing counter: %v", err)
	}
}
