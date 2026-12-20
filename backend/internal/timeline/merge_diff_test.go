package timeline

import (
	"fmt"
	"math/rand/v2"
	"sort"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// The differential tests below compare Merge and markRefills with frozen copies of their implementations as of the
// home-merge audit (merge.go and service.go at bc17098). A faster implementation must agree with the reference on every
// field of the result, including which pointer survives for a duplicated post. Change the references only for an
// intended behavior change, never to make a rewrite pass.

func mergeReference(sources []Source, limit int, keep func(*posts.Post) bool) Page {
	if limit < 1 {
		limit = 1
	}
	total := 0
	var bound posts.Position
	hasBound := false
	for _, s := range sources {
		total += len(s.Posts)
		if !s.Filled || len(s.Posts) == 0 {
			continue
		}
		last := PositionOf(s.Posts[0])
		for _, p := range s.Posts[1:] {
			if pos := PositionOf(p); Compare(pos, last) > 0 {
				last = pos
			}
		}
		if !hasBound || Compare(last, bound) < 0 {
			bound = last
			hasBound = true
		}
	}
	all := make([]*posts.Post, 0, total)
	for _, source := range sources {
		for _, p := range source.Posts {
			if !hasBound || Compare(PositionOf(p), bound) <= 0 {
				all = append(all, p)
			}
		}
	}
	if len(all) == 0 {
		return Page{}
	}
	sort.SliceStable(all, func(i, j int) bool { return Compare(PositionOf(all[i]), PositionOf(all[j])) < 0 })

	newest := PositionOf(all[0])
	out := Page{Newest: &newest, Items: make([]*posts.Post, 0, min(limit, len(all)))}
	for i, p := range all {
		if i > 0 && all[i-1].ID == p.ID {
			continue
		}
		if keep != nil && !keep(p) {
			out.Filtered++
			continue
		}
		if len(out.Items) == limit {
			out.HasMore = true
			break
		}
		out.Items = append(out.Items, p)
	}
	if out.HasMore {
		out.Last = PositionOf(out.Items[len(out.Items)-1])
	} else {
		out.Last = PositionOf(all[len(all)-1])
		out.HasMore = hasBound
	}
	return out
}

func markRefillsReference(cs []chunkState, extra []Source, limit int) int {
	var all []posts.Position
	for _, src := range extra {
		for _, p := range src.Posts {
			all = append(all, PositionOf(p))
		}
	}
	for i := range cs {
		for _, p := range cs[i].posts {
			all = append(all, PositionOf(p))
		}
	}
	var cut *posts.Position
	if len(all) >= limit {
		sort.Slice(all, func(i, j int) bool { return Compare(all[i], all[j]) < 0 })
		cut = &all[limit-1]
	}
	n := 0
	for i := range cs {
		c := &cs[i]
		if !c.filled || len(c.posts) == 0 {
			continue
		}
		if cut == nil || Compare(PositionOf(c.posts[len(c.posts)-1]), *cut) < 0 {
			c.need = true
			n++
		}
	}
	return n
}

// diffCase is one random home-shaped input: chunk sources and per-author runs, drawn from one pool of posts so the same
// post can appear in several sources, sometimes as a different pointer (a cached copy next to a fresh read).
type diffCase struct {
	runs   [][]*posts.Post // author-recent runs, each newest first
	chunks []Source        // chunk query results, each newest first
	limit  int
	keep   func(*posts.Post) bool
}

func randomDiffCase(r *rand.Rand) diffCase {
	poolSize := 1 + r.IntN(120)
	pool := make([]*posts.Post, poolSize)
	for i := range pool {
		// Few distinct times so (createdAt, id) ties on createdAt are common; ids stay unique.
		pool[i] = &posts.Post{ID: pid(int64(i + 1)), AuthorID: fmt.Sprintf("a%d", r.IntN(8)), CreatedAt: time.UnixMilli(int64(r.IntN(40))).UTC()}
		if r.IntN(6) == 0 {
			pool[i].Moderation = "TAKEN_DOWN"
		}
	}
	pick := func() []*posts.Post {
		n := r.IntN(min(poolSize, 25) + 1)
		seen := map[int]bool{}
		var out []*posts.Post
		for range n {
			i := r.IntN(poolSize)
			if seen[i] {
				continue
			}
			seen[i] = true
			p := pool[i]
			if r.IntN(4) == 0 {
				cp := *p // same post, different pointer
				p = &cp
			}
			out = append(out, p)
		}
		sortDesc(out)
		return out
	}
	c := diffCase{limit: r.IntN(60) - 2} // includes limit < 1, which Merge treats as 1
	for range r.IntN(6) {
		c.runs = append(c.runs, pick())
	}
	for range r.IntN(6) {
		c.chunks = append(c.chunks, Source{Posts: pick(), Filled: r.IntN(2) == 0})
	}
	switch r.IntN(3) {
	case 1:
		c.keep = moderationVisible
	case 2:
		c.keep = func(p *posts.Post) bool { return p.AuthorID != "a3" }
	}
	return c
}

// sources is the input homeSources builds today: one pseudo source holding every run, then the chunks.
func (c diffCase) sources() []Source {
	var out []Source
	if len(c.runs) > 0 {
		out = append(out, pseudoSource(c.runs))
	}
	return append(out, c.chunks...)
}

// runSources is the same input with each run as its own source, the shape a run-aware merge takes.
func (c diffCase) runSources() []Source {
	var out []Source
	for _, r := range c.runs {
		out = append(out, Source{Posts: r})
	}
	return append(out, c.chunks...)
}

func samePage(t *testing.T, label string, got, want Page) {
	t.Helper()
	if len(got.Items) != len(want.Items) {
		t.Fatalf("%s: %d items, want %d (%v vs %v)", label, len(got.Items), len(want.Items), idsOf(got.Items), idsOf(want.Items))
	}
	for i := range got.Items {
		if got.Items[i] != want.Items[i] {
			t.Fatalf("%s: item %d is %s@%p, want %s@%p", label, i, got.Items[i].ID, got.Items[i], want.Items[i].ID, want.Items[i])
		}
	}
	if (got.Newest == nil) != (want.Newest == nil) || (got.Newest != nil && *got.Newest != *want.Newest) {
		t.Fatalf("%s: Newest %v, want %v", label, got.Newest, want.Newest)
	}
	if got.Last != want.Last || got.HasMore != want.HasMore || got.Filtered != want.Filtered {
		t.Fatalf("%s: (Last %v HasMore %v Filtered %d), want (%v %v %d)", label, got.Last, got.HasMore, got.Filtered, want.Last, want.HasMore, want.Filtered)
	}
}

func TestMergeDiffReference(t *testing.T) {
	t.Parallel()
	r := rand.New(rand.NewPCG(1, 2))
	for iter := range 10_000 {
		c := randomDiffCase(r)
		samePage(t, fmt.Sprintf("iter %d", iter), Merge(c.sources(), c.limit, c.keep), mergeReference(c.sources(), c.limit, c.keep))
	}
}

// TestMergeDiffRunSources pins that passing the author-recent runs as separate sources, instead of one concatenated
// pseudo source, does not change the page: runs are never Filled, and the stable order of duplicates follows source
// order either way.
func TestMergeDiffRunSources(t *testing.T) {
	t.Parallel()
	r := rand.New(rand.NewPCG(3, 4))
	for iter := range 10_000 {
		c := randomDiffCase(r)
		samePage(t, fmt.Sprintf("iter %d", iter), Merge(c.runSources(), c.limit, c.keep), mergeReference(c.sources(), c.limit, c.keep))
	}
}

func TestMarkRefillsDiffReference(t *testing.T) {
	t.Parallel()
	r := rand.New(rand.NewPCG(5, 6))
	for iter := range 10_000 {
		c := randomDiffCase(r)
		limit := max(c.limit, 1) // homeSources passes a clamped page size
		var extra []Source
		if len(c.runs) > 0 {
			extra = []Source{pseudoSource(c.runs)}
		}
		got := make([]chunkState, len(c.chunks))
		want := make([]chunkState, len(c.chunks))
		for i, ch := range c.chunks {
			got[i] = chunkState{posts: ch.Posts, filled: ch.Filled}
			want[i] = got[i]
		}
		gn, wn := markRefills(got, extra, limit), markRefillsReference(want, extra, limit)
		if gn != wn {
			t.Fatalf("iter %d: markRefills marked %d chunks, reference %d", iter, gn, wn)
		}
		for i := range got {
			if got[i].need != want[i].need {
				t.Fatalf("iter %d: chunk %d need=%v, reference %v", iter, i, got[i].need, want[i].need)
			}
		}
	}
}
