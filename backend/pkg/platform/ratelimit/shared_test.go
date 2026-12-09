package ratelimit

import (
	"context"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"
)

// memCounter is a SharedCounter in memory: what two instances would both see in Firestore.
type memCounter struct {
	mu      sync.Mutex
	n       map[string]int64
	expire  map[string]time.Time
	err     error
	calls   int
	lastErr error // the context's Err at the last call
}

func newMemCounter() *memCounter {
	return &memCounter{n: map[string]int64{}, expire: map[string]time.Time{}}
}

func (m *memCounter) Reserve(ctx context.Context, id string, n, limit int64, expireAt time.Time) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.calls++
	m.lastErr = ctx.Err()
	if m.err != nil {
		return false, m.err
	}
	if n > limit-m.n[id] {
		return false, nil
	}
	m.n[id] += n
	m.expire[id] = expireAt
	return true, nil
}

func (m *memCounter) Release(ctx context.Context, id string, n int64) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.calls++
	m.lastErr = ctx.Err()
	if m.err != nil {
		return m.err
	}
	m.n[id] = max(m.n[id]-n, 0)
	return nil
}

func (m *memCounter) total() int64 {
	m.mu.Lock()
	defer m.mu.Unlock()
	var t int64
	for _, v := range m.n {
		t += v
	}
	return t
}

func fixedClock(t time.Time) func() time.Time { return func() time.Time { return t } }

// Two instances with their own in-memory caps of 5 share one counter: together they admit 5, not 10.
func TestSharedDailyCap_HoldsAcrossInstances(t *testing.T) {
	ctx := context.Background()
	shared := newMemCounter()
	now := fixedClock(time.Date(2026, 12, 9, 12, 0, 0, 0, time.UTC))
	a := NewDailyCap(5).WithClock(now).WithShared(shared, "messages_daily")
	b := NewDailyCap(5).WithClock(now).WithShared(shared, "messages_daily")

	admitted := 0
	for i := 0; i < 10; i++ {
		c := a
		if i%2 == 1 {
			c = b
		}
		if c.AllowCtx(ctx, "uid-1") {
			admitted++
		}
	}
	if admitted != 5 {
		t.Fatalf("two instances admitted %d calls, want 5 (the shared cap)", admitted)
	}
	// A shared refusal gives the local unit back: instance a has counted only what it was admitted.
	if got := a.Spent("uid-1") + b.Spent("uid-1"); got != 5 {
		t.Fatalf("local counters hold %d units, want 5 (refused calls refunded)", got)
	}
	// Another key is untouched.
	if !a.AllowCtx(ctx, "uid-2") {
		t.Fatal("another uid was refused")
	}
}

// The local cap still refuses first, without a shared round trip.
func TestSharedDailyCap_LocalRefusalSkipsShared(t *testing.T) {
	shared := newMemCounter()
	c := NewDailyCap(1).WithShared(shared, "x")
	ctx := context.Background()
	if !c.AllowCtx(ctx, "k") {
		t.Fatal("first call refused")
	}
	calls := shared.calls
	if c.AllowCtx(ctx, "k") {
		t.Fatal("second call admitted over the local cap")
	}
	if shared.calls != calls {
		t.Fatal("a local refusal still called the shared counter")
	}
}

// A shared error admits on the local answer (fail open to the in-memory behaviour) and keeps the local count.
func TestSharedDailyCap_ErrorFallsBackToLocal(t *testing.T) {
	shared := newMemCounter()
	shared.err = errors.New("firestore down")
	c := NewDailyCap(2).WithShared(shared, "x")
	ctx := context.Background()
	for i := range 2 {
		if !c.AllowCtx(ctx, "k") {
			t.Fatalf("call %d within the local cap refused while the shared counter is down", i+1)
		}
	}
	if c.AllowCtx(ctx, "k") {
		t.Fatal("the local cap no longer holds while the shared counter is down")
	}
}

// AllowNUpToCtx charges n units under the lower tier limit, all or nothing, on both counters.
func TestSharedDailyCap_AllowNUpTo(t *testing.T) {
	shared := newMemCounter()
	ctx := context.Background()
	a := NewDailyCap(10).WithShared(shared, "units")
	b := NewDailyCap(10).WithShared(shared, "units")
	if !a.AllowNUpToCtx(ctx, "k", 3, 4) {
		t.Fatal("3 of 4 refused")
	}
	if b.AllowNUpToCtx(ctx, "k", 2, 4) {
		t.Fatal("instance b admitted 2 more past the shared tier limit of 4")
	}
	if b.Spent("k") != 0 {
		t.Fatalf("b kept %d units of a refused batch", b.Spent("k"))
	}
	if !b.AllowNCtx(ctx, "k", 1) {
		t.Fatal("the last unit under the tier was refused")
	}
	if !a.AllowNCtx(ctx, "k", 0) {
		t.Fatal("n=0 must always be allowed")
	}
}

// RefundCtx gives units back on both counters, even after the request context is cancelled.
func TestSharedDailyCap_RefundCtx(t *testing.T) {
	shared := newMemCounter()
	c := NewDailyCap(2).WithShared(shared, "units")
	ctx, cancel := context.WithCancel(context.Background())
	if !c.AllowNCtx(ctx, "k", 2) {
		t.Fatal("2 of 2 refused")
	}
	cancel()
	c.RefundCtx(ctx, "k", 2)
	if shared.lastErr != nil {
		t.Fatal("the shared refund ran on the cancelled request context")
	}
	if shared.total() != 0 || c.Spent("k") != 0 {
		t.Fatalf("after refund: shared %d, local %d; want 0, 0", shared.total(), c.Spent("k"))
	}
	if !c.AllowNCtx(context.Background(), "k", 2) {
		t.Fatal("refunded units were not available again")
	}
}

// The counter id names the cap and the IST day, hashes the key (no uid in a doc id), and expires two days on.
func TestSharedDailyCap_IDAndExpiry(t *testing.T) {
	shared := newMemCounter()
	ist := time.FixedZone("IST", 5*3600+30*60)
	now := time.Date(2026, 12, 9, 23, 0, 0, 0, ist)
	c := NewDailyCap(5).WithClock(fixedClock(now)).WithShared(shared, "keys_claims_daily")
	if !c.AllowCtx(context.Background(), "secret-uid") {
		t.Fatal("refused")
	}
	if len(shared.n) != 1 {
		t.Fatalf("want 1 counter, got %d", len(shared.n))
	}
	for id, exp := range shared.expire {
		if !strings.HasPrefix(id, "keys_claims_daily_2026-12-09_") {
			t.Fatalf("id %q does not name the cap and IST day", id)
		}
		if strings.Contains(id, "secret-uid") || strings.ContainsAny(id, "/") {
			t.Fatalf("id %q leaks the key or holds a path separator", id)
		}
		if want := now.UTC().Add(sharedCapTTL); !exp.Equal(want) {
			t.Fatalf("expireAt %v, want %v", exp, want)
		}
	}
	// Same key, another cap: another counter.
	other := NewDailyCap(5).WithClock(fixedClock(now)).WithShared(shared, "messages_daily")
	other.AllowCtx(context.Background(), "secret-uid")
	if len(shared.n) != 2 {
		t.Fatal("two caps shared one counter")
	}
}

// Without a shared counter the context methods are exactly the local ones.
func TestDailyCap_CtxMethodsWithoutShared(t *testing.T) {
	c := NewDailyCap(2)
	ctx := context.Background()
	if c.Shared() {
		t.Fatal("a plain cap reports shared")
	}
	if !c.AllowCtx(ctx, "k") || !c.AllowNCtx(ctx, "k", 1) || c.AllowCtx(ctx, "k") {
		t.Fatal("local semantics changed")
	}
	c.RefundCtx(ctx, "k", 1)
	if c.Spent("k") != 1 {
		t.Fatalf("spent %d after refund, want 1", c.Spent("k"))
	}
	if NewDailyCap(1).WithShared(nil, "x").Shared() {
		t.Fatal("WithShared(nil) made the cap shared")
	}
}
