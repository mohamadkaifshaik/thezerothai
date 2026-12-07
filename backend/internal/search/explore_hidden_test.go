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
