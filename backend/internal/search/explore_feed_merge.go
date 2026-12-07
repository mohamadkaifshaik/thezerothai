package search

import (
	"encoding/json"
	"time"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// exploreCand is one ranked candidate for the Explore feed, tagged with the source that supplied it.
type exploreCand struct {
	Post   *posts.Post
	Source searchv1.ExploreFeedSource
	Score  float64
}

// mergeExplore dedupes by Post.ID (priority following > viral > recommended: a post in several sources stays only
// in the highest-priority source's list), then interleaves recommended, viral, following repeating. A source with
// no candidates left gives its slot to the next source in that cycle order. At most n are returned.
func mergeExplore(following, viral, recommended []exploreCand, n int) []exploreCand {
	out, _ := mergeExplorePhase(following, viral, recommended, n, 0)
	return out
}

// mergeExplorePhase is mergeExplore starting the cycle at slot phase (0 recommended, 1 viral, 2 following). It also
// returns the phase the next page starts at: the slot after the last one taken (phase unchanged when nothing was taken).
// Carried in the token, it keeps small pages from restarting the cycle at recommended every page.
func mergeExplorePhase(following, viral, recommended []exploreCand, n, phase int) ([]exploreCand, int) {
	if n <= 0 {
		return nil, phase
	}
	seen := map[string]struct{}{}
	dedupe := func(in []exploreCand) []exploreCand {
		out := make([]exploreCand, 0, len(in))
		for _, c := range in {
			if c.Post == nil {
				continue
			}
			if _, dup := seen[c.Post.ID]; dup {
				continue
			}
			seen[c.Post.ID] = struct{}{}
			out = append(out, c)
		}
		return out
	}
	f := dedupe(following)
	v := dedupe(viral)
	r := dedupe(recommended)
	lists := [3][]exploreCand{r, v, f}
	var idx [3]int
	out := make([]exploreCand, 0, n)
	start := phase
	for len(out) < n {
		took := false
		for k := 0; k < 3 && len(out) < n; k++ {
			s := (start + k) % 3
			if idx[s] < len(lists[s]) {
				out = append(out, lists[s][idx[s]])
				idx[s]++
				took = true
				phase = (s + 1) % 3
			}
		}
		if !took {
			break
		}
	}
	return out, phase
}

// sourcePos is where one source's ranked list was left: everything ranked at or before it was served.
type sourcePos struct {
	Score float64   `json:"s"`
	At    time.Time `json:"t"`
	ID    string    `json:"i"`
}

// exploreFeedCursor is the per-source position of an Explore feed chain. A nil source has not started.
type exploreFeedCursor struct {
	SnapshotAt  time.Time  `json:"at"`
	Following   *sourcePos `json:"f,omitempty"`
	Viral       *sourcePos `json:"v,omitempty"`
	Recommended *sourcePos `json:"r,omitempty"`
	// Phase is the interleave slot the next page starts at (see mergeExplorePhase). A token without it means 0, so
	// tokens issued before the field existed stay valid.
	Phase int `json:"p,omitempty"`
}

// exploreFeedBinding keeps Explore feed tokens from opening on any other list (or for another user).
func exploreFeedBinding(uid string) string {
	return "search|" + uid + "|EXPLORE_FEED"
}

func utcPos(p *sourcePos) *sourcePos {
	if p == nil {
		return nil
	}
	q := *p
	q.At = q.At.UTC()
	return &q
}

// sealExploreCursor seals c (times in UTC RFC3339Nano via JSON) into an opaque page token.
func sealExploreCursor(key []byte, uid string, c exploreFeedCursor, now time.Time) string {
	c.SnapshotAt = c.SnapshotAt.UTC()
	c.Following, c.Viral, c.Recommended = utcPos(c.Following), utcPos(c.Viral), utcPos(c.Recommended)
	b, err := json.Marshal(c)
	if err != nil {
		return ""
	}
	return cursor.EncodePayloadAt(key, exploreFeedBinding(uid), b, now)
}

// openExploreCursor opens a non-empty token. Every failure (tamper, wrong user or binding, expired, bad JSON) is
// tokenError(). The caller treats "" as the first page.
func openExploreCursor(key []byte, uid, token string, now time.Time) (exploreFeedCursor, error) {
	b, err := cursor.DecodePayloadAt(key, exploreFeedBinding(uid), token, now)
	if err != nil {
		return exploreFeedCursor{}, tokenError()
	}
	var c exploreFeedCursor
	if err := json.Unmarshal(b, &c); err != nil || c.SnapshotAt.IsZero() || c.Phase < 0 || c.Phase > 2 { // every issued token carries its snapshot time
		return exploreFeedCursor{}, tokenError()
	}
	return c, nil
}
