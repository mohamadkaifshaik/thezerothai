package search

import (
	"math"
	"sort"
	"strings"
	"time"

	"golang.org/x/text/unicode/norm"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// hideFloor is the lowest an author's affinity weight can fall through Not-interested hides.
const hideFloor = -4

// HiddenPost is one Not-interested record: the hidden post, its author and when it was hidden.
type HiddenPost struct {
	PostID    string
	AuthorID  string
	CreatedAt time.Time
}

func ageHours(p *posts.Post, now time.Time) float64 {
	h := now.Sub(p.CreatedAt).Hours()
	if h < 0 {
		return 0
	}
	return h
}

// viralScore is (likes + 2*reposts + replies) / (ageHours+2)^1.5. ViewCount is not part of it (tie-break only).
func viralScore(p *posts.Post, now time.Time) float64 {
	eng := float64(p.LikeCount + 2*p.RepostCount + p.ReplyCount)
	return eng / math.Pow(ageHours(p, now)+2, 1.5)
}

// sortViral sorts in place, best first: score desc, then ViewCount desc, then ID asc.
func sortViral(ps []*posts.Post, now time.Time) {
	scores := make(map[*posts.Post]float64, len(ps))
	for _, p := range ps {
		scores[p] = viralScore(p, now)
	}
	sort.SliceStable(ps, func(i, j int) bool {
		a, b := ps[i], ps[j]
		if scores[a] != scores[b] {
			return scores[a] > scores[b]
		}
		if a.ViewCount != b.ViewCount {
			return a.ViewCount > b.ViewCount
		}
		return a.ID < b.ID
	})
}

// affinity holds the caller's per-author and per-hashtag weights.
type affinity struct {
	authors, tags map[string]float64
}

func foldTag(t string) string {
	return strings.ToLower(norm.NFC.String(strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(t), "#"))))
}

// buildAffinity weighs 1 per like and 1 per bookmark on the author and on each hashtag; each hide subtracts 2 from the
// hidden post's author, never below hideFloor.
func buildAffinity(liked, bookmarked []*posts.Post, hidden []HiddenPost) affinity {
	a := affinity{authors: map[string]float64{}, tags: map[string]float64{}}
	add := func(ps []*posts.Post) {
		for _, p := range ps {
			if p == nil {
				continue
			}
			a.authors[p.AuthorID]++
			for _, t := range p.Hashtags {
				if f := foldTag(t); f != "" {
					a.tags[f]++
				}
			}
		}
	}
	add(liked)
	add(bookmarked)
	for _, h := range hidden {
		w := a.authors[h.AuthorID] - 2
		if w < hideFloor {
			w = hideFloor
		}
		a.authors[h.AuthorID] = w
	}
	return a
}

// empty reports whether there is no positive author or tag weight.
func (a affinity) empty() bool {
	for _, w := range a.authors {
		if w > 0 {
			return false
		}
	}
	for _, w := range a.tags {
		if w > 0 {
			return false
		}
	}
	return true
}

// score is the author weight plus the matching tag weights plus 1/(ageHours+2); 0 when the post matches neither a
// positive author nor a positive tag.
func (a affinity) score(p *posts.Post, now time.Time) float64 {
	var s float64
	matched := false
	if w := a.authors[p.AuthorID]; w > 0 {
		s += w
		matched = true
	}
	seen := map[string]bool{}
	for _, t := range p.Hashtags {
		f := foldTag(t)
		if seen[f] {
			continue
		}
		seen[f] = true
		if w := a.tags[f]; w > 0 {
			s += w
			matched = true
		}
	}
	if !matched {
		return 0
	}
	return s + 1/(ageHours(p, now)+2)
}

// topAuthors returns up to n authors with positive weight, highest first, ties by id.
func (a affinity) topAuthors(n int) []string {
	var ids []string
	for id, w := range a.authors {
		if w > 0 {
			ids = append(ids, id)
		}
	}
	sort.Slice(ids, func(i, j int) bool {
		if a.authors[ids[i]] != a.authors[ids[j]] {
			return a.authors[ids[i]] > a.authors[ids[j]]
		}
		return ids[i] < ids[j]
	})
	if n >= 0 && len(ids) > n {
		ids = ids[:n]
	}
	return ids
}
