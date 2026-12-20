package identity

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"sync"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/ticks"
)

// fakeTickGetter serves fixed records and counts its calls and the uids each call asked for.
type fakeTickGetter struct {
	mu    sync.Mutex
	recs  map[string]TickRecord
	err   error
	calls [][]string
}

func (f *fakeTickGetter) get(_ context.Context, uids []string) (map[string]TickRecord, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, slices.Clone(uids))
	if f.err != nil {
		return nil, f.err
	}
	out := make(map[string]TickRecord, len(uids))
	for _, uid := range uids {
		if r, ok := f.recs[uid]; ok {
			out[uid] = r
		}
	}
	return out, nil
}

func (f *fakeTickGetter) callCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.calls)
}

// tickClock is a settable clock for the 60 s cache and the plusUntil comparison.
type tickClock struct {
	mu sync.Mutex
	t  time.Time
}

func (c *tickClock) now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.t
}

func (c *tickClock) advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.t = c.t.Add(d)
}

func newTickClock() *tickClock { return &tickClock{t: time.Now().UTC()} }

func ticksFor(t *testing.T, s *TickSource, uids ...string) map[string]ticks.Tick {
	t.Helper()
	got, err := s.TicksFor(context.Background(), uids)
	if err != nil {
		t.Fatalf("TicksFor: %v", err)
	}
	return got
}

func TestTicksFor_BrandWinsOverPlus(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{
		"brand":      {Active: true, Brand: true},
		"brand-plus": {Active: true, Brand: true, PlusUntil: clk.now().Add(time.Hour)},
	}}
	s := NewTickSource(g.get, clk.now, func(string) bool { return false })
	got := ticksFor(t, s, "brand", "brand-plus")
	if got["brand"] != ticks.TickBrand || got["brand-plus"] != ticks.TickBrand {
		t.Fatalf("got %v, want TickBrand for both", got)
	}
}

func TestTicksFor_PersonWhilePlusUntilInFutureNoneAfter(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{
		"plus":    {Active: true, PlusUntil: clk.now().Add(10 * time.Second)},
		"expired": {Active: true, PlusUntil: clk.now().Add(-time.Second)},
		"never":   {Active: true},
	}}
	s := NewTickSource(g.get, clk.now, nil)
	got := ticksFor(t, s, "plus", "expired", "never")
	if got["plus"] != ticks.TickPerson {
		t.Errorf("plus = %v, want TickPerson", got["plus"])
	}
	if got["expired"] != ticks.TickNone || got["never"] != ticks.TickNone {
		t.Errorf("expired = %v, never = %v, want TickNone", got["expired"], got["never"])
	}
	// The expiry falls inside the 60 s cache window: the cached plusUntil is evaluated against now, so the tick goes.
	clk.advance(11 * time.Second)
	got = ticksFor(t, s, "plus")
	if got["plus"] != ticks.TickNone {
		t.Errorf("after plusUntil: plus = %v, want TickNone", got["plus"])
	}
	if n := g.callCount(); n != 1 {
		t.Errorf("getter calls = %d, want 1 (second answer from cache)", n)
	}
}

func TestTicksFor_DevOverrideAsPersonNotOverBrand(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{
		"tester":    {Active: true},
		"brand":     {Active: true, Brand: true},
		"other":     {Active: true},
		"suspended": {Active: false},
	}}
	override := func(uid string) bool { return uid == "tester" || uid == "brand" || uid == "suspended" }
	s := NewTickSource(g.get, clk.now, override)
	got := ticksFor(t, s, "tester", "brand", "other", "suspended")
	want := map[string]ticks.Tick{
		"tester":    ticks.TickPerson,
		"brand":     ticks.TickBrand,
		"other":     ticks.TickNone,
		"suspended": ticks.TickNone,
	}
	for uid, w := range want {
		if got[uid] != w {
			t.Errorf("%s = %v, want %v", uid, got[uid], w)
		}
	}
}

func TestTicksFor_GivesNoTickToAnAccountThatIsNotActive(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{
		// Active false: status SUSPENDED or DELETING (FirestoreTickGetter fills Active from users/{uid}.status).
		"suspended-brand": {Active: false, Brand: true},
		"deleting-plus":   {Active: false, PlusUntil: clk.now().Add(time.Hour)},
		// "missing" has no users doc: the getter returns no record for it.
	}}
	s := NewTickSource(g.get, clk.now, nil)
	got := ticksFor(t, s, "suspended-brand", "deleting-plus", "missing")
	for _, uid := range []string{"suspended-brand", "deleting-plus", "missing"} {
		if got[uid] != ticks.TickNone {
			t.Errorf("%s = %v, want TickNone", uid, got[uid])
		}
	}
	// A missing doc is cached too, so a deleted author is not reread on every response.
	ticksFor(t, s, "missing")
	if n := g.callCount(); n != 1 {
		t.Errorf("getter calls = %d, want 1", n)
	}
}

func TestTicksFor_BatchesDistinctUIDsInOneRead(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{}}
	s := NewTickSource(g.get, clk.now, nil)
	var uids []string
	for i := range 60 {
		uids = append(uids, fmt.Sprintf("u%d", i%40)) // 40 distinct, 20 repeats
	}
	got := ticksFor(t, s, uids...)
	if n := g.callCount(); n != 1 {
		t.Fatalf("getter calls = %d, want 1", n)
	}
	asked := g.calls[0]
	if len(asked) != 40 {
		t.Fatalf("getter asked for %d uids, want the 40 distinct", len(asked))
	}
	seen := map[string]bool{}
	for _, uid := range asked {
		if seen[uid] {
			t.Fatalf("getter asked for %q twice", uid)
		}
		seen[uid] = true
	}
	if len(got) != 40 {
		t.Errorf("answer has %d uids, want 40", len(got))
	}
	// Only the uncached uids are read: 40 cached + 5 new -> one call for the 5.
	more := append(slices.Clone(uids), "n1", "n2", "n3", "n4", "n5", "n1")
	ticksFor(t, s, more...)
	if n := g.callCount(); n != 2 {
		t.Fatalf("getter calls = %d, want 2", n)
	}
	if asked := g.calls[1]; len(asked) != 5 {
		t.Errorf("second read asked for %v, want the 5 new uids", asked)
	}
}

func TestTicksFor_ServesFromCacheWithin60sAndRereadsAfter(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{"a": {Active: true, Brand: true}}}
	s := NewTickSource(g.get, clk.now, nil)
	if got := ticksFor(t, s, "a"); got["a"] != ticks.TickBrand {
		t.Fatalf("a = %v, want TickBrand", got["a"])
	}
	// Brand is revoked in Firestore; the cache keeps answering for up to 60 s.
	g.mu.Lock()
	g.recs["a"] = TickRecord{Active: true}
	g.mu.Unlock()
	clk.advance(59 * time.Second)
	if got := ticksFor(t, s, "a"); got["a"] != ticks.TickBrand {
		t.Fatalf("within 60 s: a = %v, want cached TickBrand", got["a"])
	}
	if n := g.callCount(); n != 1 {
		t.Fatalf("getter calls = %d, want 1", n)
	}
	clk.advance(time.Second) // 60 s since the read
	if got := ticksFor(t, s, "a"); got["a"] != ticks.TickNone {
		t.Fatalf("after 60 s: a = %v, want TickNone (reread)", got["a"])
	}
	if n := g.callCount(); n != 2 {
		t.Fatalf("getter calls = %d, want 2", n)
	}
}

func TestTicksFor_SkipsEmptyUIDs(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{"a": {Active: true, Brand: true}}}
	s := NewTickSource(g.get, clk.now, nil)
	got := ticksFor(t, s, "", "a", "")
	if _, ok := got[""]; ok {
		t.Error("answer has an entry for the empty uid")
	}
	if slices.Contains(g.calls[0], "") {
		t.Errorf("getter asked for the empty uid: %v", g.calls[0])
	}
	// Only empty uids: no read at all.
	if got := ticksFor(t, s, "", ""); len(got) != 0 {
		t.Errorf("got %v, want empty", got)
	}
	if got := ticksFor(t, s); len(got) != 0 {
		t.Errorf("got %v, want empty", got)
	}
	if n := g.callCount(); n != 1 {
		t.Errorf("getter calls = %d, want 1", n)
	}
}

func TestTicksFor_ReturnsTheGetterError(t *testing.T) {
	clk := newTickClock()
	boom := errors.New("boom")
	g := &fakeTickGetter{err: boom}
	s := NewTickSource(g.get, clk.now, nil)
	if _, err := s.TicksFor(context.Background(), []string{"a"}); !errors.Is(err, boom) {
		t.Fatalf("err = %v, want %v", err, boom)
	}
	// Nothing was cached from the failed read: the next call reads again.
	g.mu.Lock()
	g.err = nil
	g.recs = map[string]TickRecord{"a": {Active: true, Brand: true}}
	g.mu.Unlock()
	if got := ticksFor(t, s, "a"); got["a"] != ticks.TickBrand {
		t.Fatalf("a = %v, want TickBrand", got["a"])
	}
	if n := g.callCount(); n != 2 {
		t.Fatalf("getter calls = %d, want 2", n)
	}
}

func TestTicksFor_CacheIsBounded(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{}}
	s := NewTickSource(g.get, clk.now, nil)
	batch := make([]string, 0, 1000)
	for i := range tickCacheMax/1000 + 1 {
		batch = batch[:0]
		for j := range 1000 {
			batch = append(batch, fmt.Sprintf("u%d-%d", i, j))
		}
		ticksFor(t, s, batch...)
		if n := s.cache.Len(); n > tickCacheMax {
			t.Fatalf("cache holds %d entries, bound is %d", n, tickCacheMax)
		}
	}
}

// TestTicksFor_ConcurrentCallers is for `go test -race`: many requests share one TickSource.
func TestTicksFor_ConcurrentCallers(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{"a": {Active: true, Brand: true}, "b": {Active: true, PlusUntil: clk.now().Add(time.Hour)}}}
	s := NewTickSource(g.get, clk.now, func(uid string) bool { return uid == "c" })
	var wg sync.WaitGroup
	for i := range 32 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if i%8 == 0 {
				clk.advance(61 * time.Second)
			}
			got, err := s.TicksFor(context.Background(), []string{"a", "b", "c", fmt.Sprintf("x%d", i)})
			if err != nil {
				t.Error(err)
				return
			}
			if got["a"] != ticks.TickBrand {
				t.Errorf("a = %v", got["a"])
			}
		}()
	}
	wg.Wait()
}

// TestTicksFor_FullCacheEvictsOldestNotAll pins that reaching tickCacheMax evicts the least recently used entries
// rather than dropping the whole cache (which made every cached account miss, and reread, at once).
func TestTicksFor_FullCacheEvictsOldestNotAll(t *testing.T) {
	clk := newTickClock()
	g := &fakeTickGetter{recs: map[string]TickRecord{}}
	s := NewTickSource(g.get, clk.now, nil)
	uids := make([]string, tickCacheMax+1)
	for i := range uids {
		uids[i] = fmt.Sprintf("u%06d", i)
	}
	ticksFor(t, s, uids[:tickCacheMax]...) // fills the cache exactly
	ticksFor(t, s, uids[tickCacheMax])     // one more: evicts u000000 only
	before := g.callCount()
	ticksFor(t, s, uids[1:]...)
	if got := g.callCount() - before; got != 0 {
		t.Fatalf("rereads after one eviction = %d calls, want 0 (the other %d entries stay cached)", got, tickCacheMax)
	}
	ticksFor(t, s, uids[0])
	if got := g.callCount() - before; got != 1 {
		t.Fatalf("the evicted oldest entry made %d calls, want 1", got)
	}
}
