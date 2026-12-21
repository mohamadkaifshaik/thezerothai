package timeline

import (
	"sort"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// Source is one chunk query result, or a pseudo-chunk built from author-recent cache entries, fed to Merge.
// Posts are newest first by (createdAt, postId).
type Source struct {
	Posts []*posts.Post
	// Filled is true when the source may hold more posts below its last item: a chunk query that returned
	// exactly its limit k, or a truncated cache entry.
	Filled bool
}

// Page is the result of Merge.
type Page struct {
	// Items is the page after filtering and the limit cut, newest first.
	Items []*posts.Post
	// Newest is the newest examined post (before filtering), nil when nothing was examined. The settle
	// watermark (D13) uses it as "newest returned".
	Newest *posts.Position
	// Last is where the next page resumes (strictly below it). Valid when HasMore.
	Last posts.Position
	// HasMore is true when older posts may exist below Last inside the window: the exact-prefix bound B exists
	// (some source may have more), or the limit cut dropped kept items. On a refresh it means the result does not
	// reach the old `since`, so the caller issues a gap token.
	HasMore bool
	// Filtered counts examined posts dropped by keep. Examination stops at the first kept post past limit.
	Filtered int
}

// Compare orders positions in the descending post order: negative when a is newer than b (sorts first),
// positive when a is older, 0 when equal. Post ids are fixed-width decimal Snowflakes, so the
// string comparison is the numeric one.
func Compare(a, b posts.Position) int {
	switch {
	case a.CreatedAt.After(b.CreatedAt):
		return -1
	case a.CreatedAt.Before(b.CreatedAt):
		return 1
	case a.ID > b.ID:
		return -1
	case a.ID < b.ID:
		return 1
	}
	return 0
}

// PositionOf is p's position.
func PositionOf(p *posts.Post) posts.Position {
	return posts.Position{CreatedAt: p.CreatedAt, ID: p.ID}
}

// Merge is the exact-prefix merge. It merges all sources by (createdAt, postId)
// descending, drops duplicates, and keeps only items at or after B, the newest "last item" of any Filled
// source (those sources may hold more below their last item, so nothing below B is known to be complete). The
// prefix is then filtered by keep (nil keeps everything) and cut to limit. B's source contributes its whole
// result, so a Filled source guarantees a non-empty prefix.
//
// Merge is pure: successive calls with Window{Before: Last} are a strict descending prefix of the true merge,
// with no duplicates or gaps (property-tested).
//
// The order is that of a stable sort of every source's posts concatenated in source order, but Merge never sorts:
// it splits each source into its newest-first runs (the author-recent pseudo source is one run per author, a chunk
// result is one run) and merges them with a heap, stopping one kept post past the page. Equal positions come out in
// run order, which is the stable sort's order (merge_diff_test.go pins Merge to the sorting implementation).
func Merge(sources []Source, limit int, keep func(*posts.Post) bool) Page {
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
	var below *posts.Position
	if hasBound {
		below = &bound
	}
	var h runHeap
	for _, s := range sources {
		h = h.appendRuns(s.Posts, below)
	}
	if len(h) == 0 {
		return Page{}
	}
	h.init()

	first := h.pop()
	newest := PositionOf(first)
	out := Page{Newest: &newest, Items: make([]*posts.Post, 0, min(limit, total))}
	var prev *posts.Post
	for p := first; p != nil; p = h.pop() {
		dup := prev != nil && prev.ID == p.ID
		prev = p
		if dup {
			continue
		}
		if keep != nil && !keep(p) {
			out.Filtered++
			continue
		}
		if len(out.Items) == limit {
			// One kept post past the page is all HasMore needs: keep (audience, embed and author-status checks)
			// is not run on the rest of the prefix, which the next page examines again.
			out.HasMore = true
			break
		}
		out.Items = append(out.Items, p)
	}
	if out.HasMore {
		out.Last = PositionOf(out.Items[len(out.Items)-1])
	} else {
		out.Last = PositionOf(prev) // every post at or above B was examined; prev is the oldest
		out.HasMore = hasBound
	}
	return out
}

// runCursor is the unread rest of one newest-first run.
type runCursor struct {
	ps  []*posts.Post  // unread posts, newest first; never empty while in the heap
	pos posts.Position // PositionOf(ps[0])
	seq int            // the run's order across all sources: equal positions come out in this order
}

// runHeap is a min-heap of run cursors by (pos newest first, seq).
type runHeap []runCursor

func (h runHeap) less(i, j int) bool {
	if c := Compare(h[i].pos, h[j].pos); c != 0 {
		return c < 0
	}
	return h[i].seq < h[j].seq
}

// appendRuns splits ps into maximal newest-first runs, drops from each run the posts older than below (nil keeps all),
// and appends the non-empty ones in order. It does not restore the heap order; call init after the last append.
func (h runHeap) appendRuns(ps []*posts.Post, below *posts.Position) runHeap {
	for len(ps) > 0 {
		end, prev := 1, PositionOf(ps[0])
		for end < len(ps) {
			cur := PositionOf(ps[end])
			if Compare(prev, cur) > 0 { // cur is newer than the post before it: a new run starts
				break
			}
			prev, end = cur, end+1
		}
		run := ps[:end]
		ps = ps[end:]
		// prev is the run's oldest post: a run entirely at or above below needs no search, and one whose newest post is
		// already older than below is dropped whole.
		if below != nil && Compare(prev, *below) > 0 {
			if Compare(PositionOf(run[0]), *below) > 0 {
				continue
			}
			run = run[:sort.Search(len(run), func(i int) bool { return Compare(PositionOf(run[i]), *below) > 0 })]
		}
		if len(run) > 0 {
			h = append(h, runCursor{ps: run, pos: PositionOf(run[0]), seq: len(h)})
		}
	}
	return h
}

func (h runHeap) init() {
	for i := len(h)/2 - 1; i >= 0; i-- {
		h.down(i)
	}
}

// pop returns the newest unread post and advances its run, or nil when every run is read.
func (h *runHeap) pop() *posts.Post {
	hh := *h
	if len(hh) == 0 {
		return nil
	}
	top := &hh[0]
	p := top.ps[0]
	if top.ps = top.ps[1:]; len(top.ps) > 0 {
		top.pos = PositionOf(top.ps[0])
	} else {
		n := len(hh) - 1
		hh[0] = hh[n]
		hh = hh[:n]
		*h = hh
	}
	hh.down(0)
	return p
}

func (h runHeap) down(i int) {
	n := len(h)
	for {
		l := 2*i + 1
		if l >= n {
			return
		}
		m := l
		if r := l + 1; r < n && h.less(r, l) {
			m = r
		}
		if !h.less(m, i) {
			return
		}
		h[i], h[m] = h[m], h[i]
		i = m
	}
}
