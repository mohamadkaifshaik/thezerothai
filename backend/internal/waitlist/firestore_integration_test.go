//go:build integration

package waitlist

// The Firestore store against the emulator: the same rules TestJoinIsIdempotentAndMergesPlatform and
// TestPendingAndMarkNotified prove on MemoryStore, plus concurrent joins for one email ending as one document.

import (
	"context"
	"fmt"
	"math/rand/v2"
	"os"
	"sync"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func emulatorClient(t *testing.T) *firestore.Client {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	c, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int64()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func TestFirestoreStore_Integration(t *testing.T) {
	ctx := context.Background()
	c := emulatorClient(t)
	s := NewFirestoreStore(c)
	t0 := time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)

	out, err := s.Join(ctx, Signup{Email: "a@example.com", Platform: Android, Source: "hero_play"}, t0)
	if err != nil || !out.Created || out.Platform != Android {
		t.Fatalf("first join = %+v, %v", out, err)
	}
	out, err = s.Join(ctx, Signup{Email: "a@example.com", Platform: Android, Source: "footer"}, t0.Add(time.Hour))
	if err != nil || out.Created {
		t.Fatalf("repeat join = %+v, %v", out, err)
	}
	snap, err := c.Collection(Collection).Doc(DocID("a@example.com")).Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var e Entry
	if err := snap.DataTo(&e); err != nil {
		t.Fatal(err)
	}
	if e.Email != "a@example.com" || e.Source != "hero_play" || !e.UpdatedAt.Equal(t0) || e.Status != StatusSubscribed {
		t.Fatalf("stored = %+v", e)
	}

	// Concurrent signups for one new email: one document, platform merged.
	var wg sync.WaitGroup
	for _, p := range []Platform{Android, IOS, Android, IOS} {
		wg.Add(1)
		go func(p Platform) {
			defer wg.Done()
			if _, err := s.Join(ctx, Signup{Email: "race@example.com", Platform: p}, t0); err != nil {
				t.Error(err)
			}
		}(p)
	}
	wg.Wait()
	cnt, err := s.Counts(ctx)
	if err != nil || cnt[Android] != 1 || cnt[Both] != 1 || cnt[IOS] != 0 {
		t.Fatalf("counts = %v, %v; want a@ android and race@ both", cnt, err)
	}

	pending, err := s.Pending(ctx, Android)
	if err != nil || len(pending) != 2 {
		t.Fatalf("pending android = %+v, %v", pending, err)
	}
	n, err := s.MarkNotified(ctx, Android, []string{"A@example.com", "race@example.com", "missing@example.com"}, t0.Add(2*time.Hour))
	if err != nil || n != 2 {
		t.Fatalf("MarkNotified = %d, %v", n, err)
	}
	if p, _ := s.Pending(ctx, Android); len(p) != 0 {
		t.Fatalf("pending after mark = %+v", p)
	}
	if p, _ := s.Pending(ctx, IOS); len(p) != 1 || p[0].Email != "race@example.com" {
		t.Fatalf("pending ios = %+v", p)
	}
	if ok, err := s.Remove(ctx, "a@example.com"); !ok || err != nil {
		t.Fatalf("Remove = %v, %v", ok, err)
	}
	if ok, _ := s.Remove(ctx, "a@example.com"); ok {
		t.Fatal("second Remove = true")
	}
}
