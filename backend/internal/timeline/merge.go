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
//nolint:dupl // merge_diff_test.go keeps a frozen copy as the reference a faster rewrite is checked against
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
		out.Last = PositionOf(all[len(all)-1])
		out.HasMore = hasBound
	}
	return out
}
