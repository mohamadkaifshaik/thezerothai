package search

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"

	"connectrpc.com/connect"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// TestPrefixCache_LookupCachesPerPrefix (F36): one directory read per prefix within the TTL while the entry covers the
// limit, the hit flag reports it, an error is not cached, and SearchHandles is the same read without the flag.
func TestPrefixCache_LookupCachesPerPrefix(t *testing.T) {
	dir := &fakeDir{}
	for _, h := range []string{"alice", "alina", "bob"} {
		dir.users = append(dir.users, user(h))
	}
	pc := NewPrefixCache(dir, 0)
	ctx := context.Background()
	for i, want := range []bool{false, true} {
		got, hit, err := pc.Lookup(ctx, "al", 20)
		if err != nil || hit != want || len(got) != 2 {
			t.Fatalf("lookup %d = %d rows, hit %v, %v; want 2, %v", i, len(got), hit, err, want)
		}
	}
	if got, hit, _ := pc.Lookup(ctx, "al", 1); !hit || len(got) != 1 || got[0].Handle != "alice" {
		t.Errorf("a narrower limit = %d rows, hit %v; want the first row of the wider entry", len(got), hit)
	}
	if rows, err := pc.SearchHandles(ctx, "al", 20); err != nil || len(rows) != 2 {
		t.Errorf("SearchHandles = %d, %v", len(rows), err)
	}
	if fmt.Sprint(dir.calls) != "[al/20]" {
		t.Errorf("directory calls = %v", dir.calls)
	}
	dir.err = errors.New("down")
	if _, _, err := pc.Lookup(ctx, "bo", 20); err == nil {
		t.Fatal("no error")
	}
	dir.err = nil
	if _, hit, err := pc.Lookup(ctx, "bo", 20); err != nil || hit {
		t.Errorf("after an error: hit %v, %v; the failure must not be cached", hit, err)
	}
}

// TestPrefixCache_Coverage: an entry read at limit n answers any limit up to n; a complete entry (fewer rows than n)
// answers any limit; a full entry read at a smaller limit is read again at the wider one, and the wider entry then
// answers the narrower limit too.
func TestPrefixCache_Coverage(t *testing.T) {
	ctx := context.Background()
	t.Run("a complete entry answers a wider limit", func(t *testing.T) {
		dir := &fakeDir{users: []identity.Profile{user("alice"), user("alina")}}
		pc := NewPrefixCache(dir, 0)
		if _, hit, _ := pc.Lookup(ctx, "al", 5); hit {
			t.Fatal("first lookup hit")
		}
		if got, hit, _ := pc.Lookup(ctx, "al", 20); !hit || len(got) != 2 {
			t.Errorf("wider limit on a complete entry = %d rows, hit %v; want 2, a hit", len(got), hit)
		}
		if fmt.Sprint(dir.calls) != "[al/5]" {
			t.Errorf("directory calls = %v, want [al/5]", dir.calls)
		}
	})
	t.Run("a full entry is read again at a wider limit", func(t *testing.T) {
		dir := &fakeDir{}
		for i := 0; i < 30; i++ {
			dir.users = append(dir.users, user(fmt.Sprintf("al%02d", i)))
		}
		pc := NewPrefixCache(dir, 0)
		if got, _, _ := pc.Lookup(ctx, "al", 5); len(got) != 5 {
			t.Fatalf("limit 5 = %d rows", len(got))
		}
		got, hit, _ := pc.Lookup(ctx, "al", 10)
		if hit || len(got) != 10 {
			t.Errorf("limit 10 after a full limit-5 entry = %d rows, hit %v; want 10 rows from a new read", len(got), hit)
		}
		if got, hit, _ := pc.Lookup(ctx, "al", 5); !hit || len(got) != 5 || got[4].Handle != "al04" {
			t.Errorf("limit 5 after the wider entry = %d rows, hit %v; want the first 5 from the cache", len(got), hit)
		}
		if fmt.Sprint(dir.calls) != "[al/5 al/10]" {
			t.Errorf("directory calls = %v, want [al/5 al/10]", dir.calls)
		}
	})
	t.Run("an answer cannot grow the shared entry", func(t *testing.T) {
		dir := &fakeDir{}
		for i := 0; i < 10; i++ {
			dir.users = append(dir.users, user(fmt.Sprintf("al%02d", i)))
		}
		pc := NewPrefixCache(dir, 0)
		if _, _, err := pc.Lookup(ctx, "al", 10); err != nil {
			t.Fatal(err)
		}
		got, _, _ := pc.Lookup(ctx, "al", 3)
		if grown := append(got, user("intruder")); grown[3].Handle != "intruder" {
			t.Fatalf("append = %v", grown[3].Handle)
		}
		if again, _, _ := pc.Lookup(ctx, "al", 10); again[3].Handle != "al03" {
			t.Errorf("row 3 = %s after a caller appended to a narrower answer; the entry was written", again[3].Handle)
		}
	})
}

// TestPrefixCache_ConcurrentMissesShareOneRead: many callers missing the same (prefix, limit) at once cause one
// directory read.
func TestPrefixCache_ConcurrentMissesShareOneRead(t *testing.T) {
	dir := &gatedDir{fakeDir: fakeDir{users: []identity.Profile{user("alice"), user("alina")}}, gate: make(chan struct{})}
	pc := NewPrefixCache(dir, 0)
	const callers = 16
	var wg sync.WaitGroup
	errs := make(chan error, callers)
	for i := 0; i < callers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			got, _, err := pc.Lookup(context.Background(), "al", 10)
			if err == nil && len(got) != 2 {
				err = fmt.Errorf("%d rows, want 2", len(got))
			}
			errs <- err
		}()
	}
	close(dir.gate)
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Error(err)
		}
	}
	if n := dir.callCount(); n != 1 {
		t.Errorf("directory calls = %d, want 1", n)
	}
}

// gatedDir is fakeDir whose reads wait for gate, so concurrent callers pile up behind the first.
type gatedDir struct {
	fakeDir
	gate chan struct{}
}

func (d *gatedDir) SearchHandles(ctx context.Context, prefix string, limit int) ([]identity.Profile, error) {
	<-d.gate
	return d.fakeDir.SearchHandles(ctx, prefix, limit)
}

// TestPrefixCache_SharedWithSearchPeople (F36): with PeopleDeps.Prefixes set, SearchPeople fills the cache another module
// reads, so a member search after a people search with the same prefix is a hit (one directory read in total).
func TestPrefixCache_SharedWithSearchPeople(t *testing.T) {
	dir := &fakeDir{}
	dir.users = append(dir.users, user("alice"))
	pc := NewPrefixCache(dir, 10)
	reg := flags.NewRegistry(flags.Spec{Name: FlagSearch, Mode: flags.On})
	srv := NewServer(New(reg, WithPeople(PeopleDeps{Directory: dir, Graph: &peopleFakeGraph{snaps: map[string]graph.Snapshot{}}, Prefixes: pc})))
	if _, err := srv.SearchPeople(signedIn("me"), connect.NewRequest(&searchv1.SearchPeopleRequest{Query: "al", Limit: 20})); err != nil {
		t.Fatal(err)
	}
	if _, hit, err := pc.Lookup(context.Background(), "al", 20); err != nil || !hit {
		t.Fatalf("hit %v, %v; want the entry SearchPeople filled", hit, err)
	}
	if len(dir.calls) != 1 {
		t.Errorf("directory calls = %v, want 1", dir.calls)
	}
}
