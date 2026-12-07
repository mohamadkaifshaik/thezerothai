package search

import (
	"context"
	"errors"
	"strings"
	"sync"
	"testing"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// memHidden is an in-memory HiddenStore: Add keeps the first record of a post, Newest is newest first.
type memHidden struct {
	mu     sync.Mutex
	docs   map[string]HiddenPost
	adds   int
	newest int // how many Newest calls
	lastN  int
}

func (m *memHidden) Add(_ context.Context, _ string, h HiddenPost) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.adds++
	if m.docs == nil {
		m.docs = map[string]HiddenPost{}
	}
	if _, ok := m.docs[h.PostID]; !ok {
		m.docs[h.PostID] = h
	}
	return nil
}

func (m *memHidden) Newest(_ context.Context, _ string, n int) ([]HiddenPost, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.newest++
	m.lastN = n
	var out []HiddenPost
	for _, h := range m.docs {
		out = append(out, h)
	}
	return out, nil
}

// getReader adds Get and GetMany over a fixed post set to fakeReader.
type getReader struct {
	*fakeReader
	byID map[string]*posts.Post
}

func (g getReader) Get(_ context.Context, id string) (*posts.Post, error) {
	if p, ok := g.byID[id]; ok {
		return p, nil
	}
	return nil, posts.ErrNotFound
}

func (g getReader) GetMany(_ context.Context, ids []string) (map[string]*posts.Post, error) {
	for _, id := range ids {
		if id == "" || strings.Contains(id, "/") {
			return nil, posts.ErrInvalidID
		}
	}
	out := map[string]*posts.Post{}
	for _, id := range ids {
		if p, ok := g.byID[id]; ok {
			out[id] = p
		}
	}
	return out, nil
}

func hiddenRuntime(t *testing.T, ps ...*posts.Post) (*postsRuntime, *memHidden) {
	t.Helper()
	by := map[string]*posts.Post{}
	for _, p := range ps {
		by[p.ID] = p
	}
	r := newRig(nil, func(r *rig, d *PostsDeps, _ flagMap) { d.Posts = getReader{r.reader, by} })
	rt := r.svc.(*service).pr
	h := &memHidden{}
	rt.hidden = h
	return rt, h
}

func TestMarkNotInterestedIdempotent(t *testing.T) {
	p := mkPost(1, "a")
	rt, h := hiddenRuntime(t, p)
	for i := 0; i < 2; i++ {
		if err := rt.markNotInterested(context.Background(), "u", p.ID); err != nil {
			t.Fatalf("call %d: %v", i+1, err)
		}
	}
	if len(h.docs) != 1 || h.docs[p.ID].AuthorID != "a" {
		t.Fatalf("docs = %+v, want one record by author a", h.docs)
	}
}

func TestMarkNotInterestedInvisiblePostRefused(t *testing.T) {
	gone := mkPost(1, "a", func(p *posts.Post) { p.Moderation = posts.ModerationTakenDown })
	blocked := mkPost(2, "b")
	rt, h := hiddenRuntime(t, gone, blocked)
	rt.d.Graph.(*fakeGraph).snap.Blocked["b"] = true
	for _, id := range []string{gone.ID, blocked.ID, "missing"} {
		err := rt.markNotInterested(context.Background(), "u", id)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeNotFound {
			t.Fatalf("%s: err = %v, want NOT_FOUND", id, err)
		}
	}
	if h.adds != 0 {
		t.Fatalf("adds = %d, want 0", h.adds)
	}
}

func TestHiddenSetCachedThenInvalidatedByOwnWrite(t *testing.T) {
	p := mkPost(1, "a")
	rt, h := hiddenRuntime(t, p)
	ctx := context.Background()
	for i := 0; i < 2; i++ {
		if _, err := rt.hiddenSet(ctx, "u"); err != nil {
			t.Fatal(err)
		}
	}
	if h.newest != 1 {
		t.Fatalf("Newest calls = %d after two reads, want 1 (cached)", h.newest)
	}
	if err := rt.markNotInterested(ctx, "u", p.ID); err != nil {
		t.Fatal(err)
	}
	got, err := rt.hiddenSet(ctx, "u")
	if err != nil {
		t.Fatal(err)
	}
	if h.newest != 2 || len(got) != 1 || got[0].PostID != p.ID {
		t.Fatalf("after own write: newest=%d got=%+v, want a re-read with the new record", h.newest, got)
	}
	if _, err := rt.hiddenSet(ctx, "other"); err != nil || h.newest != 3 {
		t.Fatalf("another uid must read on its own: newest=%d err=%v", h.newest, err)
	}
}

func TestHiddenSetReadsNewest500(t *testing.T) {
	rt, h := hiddenRuntime(t)
	if _, err := rt.hiddenSet(context.Background(), "u"); err != nil {
		t.Fatal(err)
	}
	if h.lastN != 500 {
		t.Fatalf("Newest asked for %d, want 500", h.lastN)
	}
}

func TestMarkNotInterestedInvalidIDNotFound(t *testing.T) {
	rt, h := hiddenRuntime(t)
	for _, id := range []string{"", "a/b"} {
		err := rt.markNotInterested(context.Background(), "u", id)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeNotFound {
			t.Fatalf("%q: err = %v, want NOT_FOUND", id, err)
		}
	}
	if h.adds != 0 {
		t.Fatalf("adds = %d, want 0", h.adds)
	}
}

// countingGetReader counts GetMany calls.
type countingGetReader struct {
	getReader
	n *int
}

func (c countingGetReader) GetMany(ctx context.Context, ids []string) (map[string]*posts.Post, error) {
	*c.n++
	return c.getReader.GetMany(ctx, ids)
}

// An id Firestore would reject as a document id (over 1500 bytes, "." or "..", or of the reserved __x__ shape) is the
// same NOT_FOUND before any read: no post lookup, no write.
func TestMarkNotInterestedMalformedIDRefusedBeforeAnyRead(t *testing.T) {
	rt, h := hiddenRuntime(t)
	reads := 0
	rt.d.Posts = countingGetReader{rt.d.Posts.(getReader), &reads}
	for _, id := range []string{strings.Repeat("7", 1501), "__x__", "__name__", ".", ".."} {
		err := rt.markNotInterested(context.Background(), "u", id)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeNotFound || ae.Error() != postNotFound().Error() {
			t.Fatalf("%.20q: err = %v, want the post NOT_FOUND", id, err)
		}
	}
	if reads != 0 || h.adds != 0 {
		t.Fatalf("reads = %d adds = %d, want 0 and 0", reads, h.adds)
	}
	// A 1500-byte id is still looked up (missing here, so NOT_FOUND after one read).
	if err := rt.markNotInterested(context.Background(), "u", strings.Repeat("7", 1500)); err == nil || reads != 1 {
		t.Fatalf("1500-byte id: err = %v reads = %d, want NOT_FOUND after one read", err, reads)
	}
}

// gatedHidden is a memHidden whose first Newest takes its result, then signals entered and waits for release before
// returning it: a read that started before a write and returns after it. Later reads pass through.
type gatedHidden struct {
	*memHidden
	entered, release chan struct{}
	once             sync.Once
}

func (g *gatedHidden) Newest(ctx context.Context, uid string, n int) ([]HiddenPost, error) {
	hs, err := g.memHidden.Newest(ctx, uid, n)
	g.once.Do(func() {
		g.entered <- struct{}{}
		<-g.release
	})
	return hs, err
}

// A hidden-set read that started before a Not interested write must not put its stale set back in the cache after
// the write's invalidation: the next read sees the new record.
func TestHiddenSetStaleReadNotCachedAfterWrite(t *testing.T) {
	p := mkPost(1, "a")
	rt, mem := hiddenRuntime(t, p)
	g := &gatedHidden{memHidden: mem, entered: make(chan struct{}), release: make(chan struct{})}
	rt.hidden = g
	ctx := context.Background()
	done := make(chan []HiddenPost)
	go func() {
		hs, err := rt.hiddenSet(ctx, "u")
		if err != nil {
			t.Error(err)
		}
		done <- hs
	}()
	<-g.entered // the read holds the set from before the write
	if err := rt.markNotInterested(ctx, "u", p.ID); err != nil {
		t.Fatal(err)
	}
	close(g.release)
	if stale := <-done; len(stale) != 0 {
		t.Fatalf("the in-flight read returned %+v, want the set from before the write", stale)
	}
	got, err := rt.hiddenSet(ctx, "u")
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 1 || got[0].PostID != p.ID {
		t.Fatalf("after the write: %+v, want the new record (the stale read was cached)", got)
	}
}

// hiddenSet hands each caller its own slice: mutating it never changes what the next caller gets.
func TestHiddenSetReturnsACopy(t *testing.T) {
	p := mkPost(1, "a")
	rt, _ := hiddenRuntime(t, p)
	ctx := context.Background()
	if err := rt.markNotInterested(ctx, "u", p.ID); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ { // the read that fills the cache, then a cache hit
		hs, err := rt.hiddenSet(ctx, "u")
		if err != nil || len(hs) != 1 {
			t.Fatalf("read %d: %+v %v", i, hs, err)
		}
		hs[0].PostID = "mutated"
	}
	if hs, _ := rt.hiddenSet(ctx, "u"); len(hs) != 1 || hs[0].PostID != p.ID {
		t.Fatalf("cached set = %+v, want it untouched by callers", hs)
	}
}

// Explore never lists a REPOST: Not interested on a repost id is the post NOT_FOUND and writes nothing (it would
// otherwise record the reposter as the author).
func TestMarkNotInterestedRepostRefused(t *testing.T) {
	rp := mkPost(1, "reposter", func(p *posts.Post) { p.Kind, p.EmbeddedAuthorID = posts.KindRepost, "orig" })
	rt, h := hiddenRuntime(t, rp)
	err := rt.markNotInterested(context.Background(), "u", rp.ID)
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeNotFound || ae.Error() != postNotFound().Error() {
		t.Fatalf("err = %v, want the post NOT_FOUND", err)
	}
	if h.adds != 0 {
		t.Fatalf("adds = %d, want 0", h.adds)
	}
}
