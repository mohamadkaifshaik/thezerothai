package timeline

import (
	"context"
	"fmt"
	"math/rand"
	"os"
	"sort"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"connectrpc.com/connect"

	timelinev1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// meteredPosts wraps fakePosts with a modelled Firestore round trip per chunk query and counts queries and rows read
// (Firestore charges max(rows, 1) per query).
type meteredPosts struct {
	*fakePosts
	latency time.Duration
	queries atomic.Int64
	reads   atomic.Int64
	noCache bool
}

func (m *meteredPosts) AuthorRecent(a string) (posts.Recent, bool) {
	if m.noCache {
		return posts.Recent{}, false
	}
	return m.fakePosts.AuthorRecent(a)
}

func (m *meteredPosts) ByAuthors(ctx context.Context, authors []string, w posts.Window, limit int) ([]*posts.Post, error) {
	if m.latency > 0 {
		select {
		case <-time.After(m.latency):
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	ps, err := m.fakePosts.ByAuthors(ctx, authors, w, limit)
	m.queries.Add(1)
	m.reads.Add(int64(max(len(ps), 1)))
	return ps, err
}

// seedHeavyFeed makes caller follow f authors with a skewed activity profile: a third are dormant (a few posts more
// than 30 days old), the rest post at a Pareto-ish rate over the last 14 days. Deterministic for a given seed.
func seedHeavyFeed(r *rig, caller string, f int, seed int64) int {
	rng := rand.New(rand.NewSource(seed))
	authors := append(r.follow(caller, f), caller)
	total := 0
	for i, a := range authors {
		n := 3
		maxAge := 90 * 24 * time.Hour
		if i%3 != 0 {
			n = 1 + int(40/(0.2+rng.Float64()*5)) // 8..200, most authors low
			maxAge = 14 * 24 * time.Hour
		}
		for j := 0; j < n; j++ {
			age := time.Duration(rng.Int63n(int64(maxAge)))
			if i%3 == 0 {
				age += 30 * 24 * time.Hour
			}
			r.posts.add(a, r.ms(-age))
			total++
		}
	}
	return total
}

type homeLoadResult struct {
	firstLatency           time.Duration
	firstPosts             int
	firstQueries, reads    int64
	scrollCalls            int
	scrollQueries          int64
	scrollReads            int64
	scrollLatency          time.Duration
	scrollPostsCollected   int
	concurrentP50, concP95 time.Duration
}

// runHomeLoad measures, at following count f: one cold first page; then the calls, queries, reads and wall time a
// client spends to collect `want` posts by scrolling; then `conc` concurrent cold opens by distinct heavy users
// sharing one instance (shared chunk-read budget).
func runHomeLoad(t *testing.T, f, want, conc int, lat time.Duration) homeLoadResult {
	t.Helper()
	var res homeLoadResult
	r := newRig(t)
	m := &meteredPosts{fakePosts: r.posts, latency: lat}
	r.srv.deps.Posts = m
	seedHeavyFeed(r, "me", f, 1)

	start := time.Now()
	resp := r.mustHome("", "", 20)
	res.firstLatency = time.Since(start)
	res.firstPosts = len(resp.Posts)
	res.firstQueries, res.reads = m.queries.Load(), m.reads.Load()

	// Scroll: a fresh instance (no author-recent), first page then older pages until want posts.
	r2 := newRig(t)
	m2 := &meteredPosts{fakePosts: r2.posts, latency: lat}
	r2.srv.deps.Posts = m2
	seedHeavyFeed(r2, "me", f, 1)
	start = time.Now()
	page := r2.mustHome("", "", 20)
	res.scrollCalls = 1
	got := len(page.Posts)
	for got < want && page.NextPageToken != "" && res.scrollCalls < 500 {
		page = r2.mustHome("", page.NextPageToken, 20)
		res.scrollCalls++
		got += len(page.Posts)
	}
	res.scrollLatency = time.Since(start)
	res.scrollQueries, res.scrollReads = m2.queries.Load(), m2.reads.Load()
	res.scrollPostsCollected = got

	if conc > 0 {
		// conc distinct heavy callers on one instance, every call cold (noCache: as if their follow graphs were
		// disjoint), sharing the instance's chunk-read budget.
		r3 := newRig(t)
		m3 := &meteredPosts{fakePosts: r3.posts, latency: lat, noCache: true}
		r3.srv.deps.Posts = m3
		seedHeavyFeed(r3, "u0", f, 1)
		lats := make([]time.Duration, conc)
		for c := 1; c < conc; c++ {
			r3.graph.snaps[fmt.Sprintf("u%d", c)] = r3.graph.snaps["u0"]
		}
		var wg sync.WaitGroup
		for c := range conc {
			caller := fmt.Sprintf("u%d", c)
			wg.Add(1)
			go func() {
				defer wg.Done()
				st := time.Now()
				_, err := r3.srv.GetHomeTimeline(ctxFor(caller), connect.NewRequest(&timelinev1.GetHomeTimelineRequest{PageSize: 20}))
				if err != nil {
					t.Error(err)
				}
				lats[c] = time.Since(st)
			}()
		}
		wg.Wait()
		sort.Slice(lats, func(i, j int) bool { return lats[i] < lats[j] })
		res.concurrentP50 = lats[len(lats)/2]
		res.concP95 = lats[(len(lats)*95+99)/100-1]
	}
	return res
}

// TestHomeLoad prints the home-feed load table: in-process, with a modelled Firestore round trip per chunk query, so
// it shows query counts, reads, page fill and round-trip-bound latency, not real Firestore latency. Opt in:
// HOME_LOAD=1 go test -run 'TestHomeLoad$' -v ./internal/timeline/
func TestHomeLoad(t *testing.T) {
	if os.Getenv("HOME_LOAD") == "" {
		t.Skip("set HOME_LOAD=1")
	}
	lat := 30 * time.Millisecond
	t.Logf("modelled Firestore query latency %v; page_size 20; scroll target 100 posts; 20 concurrent cold opens", lat)
	t.Logf("%6s | %9s %6s %7s %6s | %6s %7s %7s %9s | %9s %9s", "F", "first ms", "posts", "queries", "reads", "calls", "queries", "reads", "scroll ms", "conc p50", "conc p95")
	for _, f := range []int{50, 300, 1000, 2000, 5000} {
		res := runHomeLoad(t, f, 100, 20, lat)
		t.Logf("%6d | %9d %6d %7d %6d | %6d %7d %7d %9d | %9d %9d", f,
			res.firstLatency.Milliseconds(), res.firstPosts, res.firstQueries, res.reads,
			res.scrollCalls, res.scrollQueries, res.scrollReads, res.scrollLatency.Milliseconds(),
			res.concurrentP50.Milliseconds(), res.concP95.Milliseconds())
	}
}

// TestHomeLoad_ConcurrentAtTheFollowingCap: 50 distinct callers at the 5,000-follow cap open Home at once on one
// instance, every call cold (noCache), sharing the instance's chunk-read budget, with a modelled Firestore round
// trip per chunk query. Every call must succeed (none starved past the RPC deadline), return posts, and p95 must stay
// under rpcDeadline. Runs in CI; TestHomeLoad prints the wider table on request.
func TestHomeLoad_ConcurrentAtTheFollowingCap(t *testing.T) {
	if testing.Short() {
		t.Skip("load test")
	}
	const (
		users     = 50
		following = 5000
	)
	r := newRig(t)
	m := &meteredPosts{fakePosts: r.posts, latency: 5 * time.Millisecond, noCache: true}
	r.srv.deps.Posts = m
	// One author in ten has a post: every 30-author chunk holds a few, so chunks fill k and refill.
	for i, a := range r.follow("u0", following) {
		if i%10 == 0 {
			r.posts.add(a, r.ms(-time.Duration(i+1)*time.Minute))
		}
	}
	lats := make([]time.Duration, users)
	errs := make([]error, users)
	counts := make([]int, users)
	// Every caller's graph is in place before any call reads the fake's map.
	for c := 1; c < users; c++ {
		r.graph.snaps[fmt.Sprintf("u%d", c)] = r.graph.snaps["u0"]
	}
	var wg sync.WaitGroup
	for c := range users {
		caller := fmt.Sprintf("u%d", c)
		wg.Add(1)
		go func() {
			defer wg.Done()
			st := time.Now()
			resp, err := r.srv.GetHomeTimeline(ctxFor(caller), connect.NewRequest(&timelinev1.GetHomeTimelineRequest{PageSize: 20}))
			lats[c] = time.Since(st)
			errs[c] = err
			if err == nil {
				counts[c] = len(resp.Msg.GetPosts())
			}
		}()
	}
	wg.Wait()
	for c, err := range errs {
		if err != nil {
			t.Fatalf("caller u%d: %v (starved of chunk reads?)", c, err)
		}
		if counts[c] == 0 {
			t.Fatalf("caller u%d got an empty first page", c)
		}
	}
	sort.Slice(lats, func(i, j int) bool { return lats[i] < lats[j] })
	p95 := lats[(users*95+99)/100-1]
	t.Logf("%d callers at F=%d: p50 %v, p95 %v, %d chunk queries", users, following, lats[users/2], p95, m.queries.Load())
	if p95 >= rpcDeadline {
		t.Fatalf("p95 = %v, want under the %v RPC deadline", p95, rpcDeadline)
	}
}
