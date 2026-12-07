package search

import (
	"testing"
	"time"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

func cands(src searchv1.ExploreFeedSource, ids ...string) []exploreCand {
	out := make([]exploreCand, len(ids))
	for i, id := range ids {
		out[i] = exploreCand{Post: &posts.Post{ID: id}, Source: src}
	}
	return out
}

func mergedIDs(cs []exploreCand) []string {
	out := make([]string, len(cs))
	for i, c := range cs {
		out[i] = c.Post.ID
	}
	return out
}

func eqStrs(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func TestMergeInterleavePattern(t *testing.T) {
	f := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "f1", "f2")
	v := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, "v1", "v2")
	r := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, "r1", "r2")
	got := mergedIDs(mergeExplore(f, v, r, 10))
	want := []string{"r1", "v1", "f1", "r2", "v2", "f2"}
	if !eqStrs(got, want) {
		t.Fatalf("got %v want %v", got, want)
	}
}

func TestMergeDedupePriority(t *testing.T) {
	f := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "x")
	v := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, "x", "v1")
	r := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, "x", "v1", "r1")
	got := mergeExplore(f, v, r, 10)
	if !eqStrs(mergedIDs(got), []string{"r1", "v1", "x"}) {
		t.Fatalf("got %v", mergedIDs(got))
	}
	for _, c := range got {
		if c.Post.ID == "x" && c.Source != searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING {
			t.Fatalf("x source = %v, want following", c.Source)
		}
		if c.Post.ID == "v1" && c.Source != searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL {
			t.Fatalf("v1 source = %v, want viral", c.Source)
		}
	}
}

func TestMergeExhaustedSourceFallsThrough(t *testing.T) {
	f := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "f1", "f2", "f3")
	v := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, "v1")
	got := mergedIDs(mergeExplore(f, v, nil, 10))
	want := []string{"v1", "f1", "f2", "f3"}
	if !eqStrs(got, want) {
		t.Fatalf("got %v want %v", got, want)
	}
	// viral empty, recommended long: slot goes to the next source in cycle order (following, then recommended).
	r := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, "r1", "r2", "r3")
	f = cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "f1")
	got = mergedIDs(mergeExplore(f, nil, r, 10))
	want = []string{"r1", "f1", "r2", "r3"}
	if !eqStrs(got, want) {
		t.Fatalf("got %v want %v", got, want)
	}
}

func TestMergeCapsAtN(t *testing.T) {
	f := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "f1", "f2")
	v := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, "v1", "v2")
	r := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, "r1", "r2")
	got := mergedIDs(mergeExplore(f, v, r, 4))
	if !eqStrs(got, []string{"r1", "v1", "f1", "r2"}) {
		t.Fatalf("got %v", got)
	}
	if n := len(mergeExplore(f, v, r, 0)); n != 0 {
		t.Fatalf("n=0 gave %d", n)
	}
}

var cursorKey = []byte("explore-cursor-key")

func TestCursorRoundTrip(t *testing.T) {
	now := time.Date(2026, 12, 7, 10, 0, 0, 123456789, time.UTC)
	want := exploreFeedCursor{
		SnapshotAt:  now,
		Following:   &sourcePos{Score: 1.5, At: now.Add(-time.Hour), ID: "p1"},
		Recommended: &sourcePos{Score: -0.25, At: now.Add(-2 * time.Hour), ID: "p2"},
	}
	tok := sealExploreCursor(cursorKey, "u1", want, now)
	if tok == "" {
		t.Fatal("empty token")
	}
	got, err := openExploreCursor(cursorKey, "u1", tok, now.Add(time.Minute))
	if err != nil {
		t.Fatal(err)
	}
	if !got.SnapshotAt.Equal(want.SnapshotAt) || got.Viral != nil ||
		got.Following == nil || *got.Following != (sourcePos{1.5, want.Following.At, "p1"}) ||
		got.Recommended == nil || got.Recommended.ID != "p2" || got.Recommended.Score != -0.25 ||
		!got.Recommended.At.Equal(want.Recommended.At) {
		t.Fatalf("got %+v want %+v", got, want)
	}
}

func TestCursorWrongUserRejected(t *testing.T) {
	now := time.Now()
	tok := sealExploreCursor(cursorKey, "u1", exploreFeedCursor{SnapshotAt: now}, now)
	if _, err := openExploreCursor(cursorKey, "u2", tok, now); err == nil || err.Error() != tokenError().Error() {
		t.Fatalf("err = %v, want tokenError", err)
	}
}

func TestCursorMediaTokenRejected(t *testing.T) {
	now := time.Now()
	tok := cursor.EncodeAt(cursorKey, mediaFeedBinding("u1"), cursor.Cursor{CreatedAt: now, DocID: "d"}, now)
	if _, err := openExploreCursor(cursorKey, "u1", tok, now); err == nil {
		t.Fatal("media token opened as explore cursor")
	}
	tok = cursor.EncodePayloadAt(cursorKey, mediaFeedBinding("u1"), []byte(`{}`), now)
	if _, err := openExploreCursor(cursorKey, "u1", tok, now); err == nil {
		t.Fatal("media-bound payload token opened as explore cursor")
	}
}

func TestCursorExpiredRejected(t *testing.T) {
	now := time.Now()
	tok := sealExploreCursor(cursorKey, "u1", exploreFeedCursor{SnapshotAt: now}, now)
	if _, err := openExploreCursor(cursorKey, "u1", tok, now.Add(25*time.Hour)); err == nil {
		t.Fatal("expired token accepted")
	}
}

func TestCursorGarbageAndBadJSONRejected(t *testing.T) {
	now := time.Now()
	if _, err := openExploreCursor(cursorKey, "u1", "garbage", now); err == nil {
		t.Fatal("garbage accepted")
	}
	tok := cursor.EncodePayloadAt(cursorKey, exploreFeedBinding("u1"), []byte(`not json`), now)
	if _, err := openExploreCursor(cursorKey, "u1", tok, now); err == nil {
		t.Fatal("bad json accepted")
	}
}

// A phase starts the cycle at that slot (0 recommended, 1 viral, 2 following) and the returned phase is the slot after
// the last one taken, so consecutive small pages continue the cycle instead of restarting it.
func TestMergeExplorePhase(t *testing.T) {
	f := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING, "f1", "f2")
	v := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, "v1", "v2")
	r := cands(searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, "r1", "r2")
	for _, tt := range []struct {
		phase, n  int
		want      []string
		wantPhase int
	}{
		{0, 1, []string{"r1"}, 1},
		{1, 1, []string{"v1"}, 2},
		{2, 1, []string{"f1"}, 0},
		{2, 2, []string{"f1", "r1"}, 1},
		{1, 10, []string{"v1", "f1", "r1", "v2", "f2", "r2"}, 1},
	} {
		got, phase := mergeExplorePhase(f, v, r, tt.n, tt.phase)
		if !eqStrs(mergedIDs(got), tt.want) || phase != tt.wantPhase {
			t.Fatalf("phase %d n %d: got %v phase %d, want %v phase %d", tt.phase, tt.n, mergedIDs(got), phase, tt.want, tt.wantPhase)
		}
	}
	// An empty slot passes to the next source; the phase follows the slot actually taken.
	got, phase := mergeExplorePhase(f, nil, r, 1, 1)
	if !eqStrs(mergedIDs(got), []string{"f1"}) || phase != 0 {
		t.Fatalf("got %v phase %d, want [f1] phase 0", mergedIDs(got), phase)
	}
	// Nothing taken: the phase is kept.
	if got, phase := mergeExplorePhase(nil, nil, nil, 3, 2); len(got) != 0 || phase != 2 {
		t.Fatalf("got %v phase %d, want nothing and phase 2", mergedIDs(got), phase)
	}
}

// The phase round-trips; a token without it (issued before the field existed) opens at phase 0; an out-of-range phase
// is a bad token.
func TestCursorPhase(t *testing.T) {
	now := time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC)
	tok := sealExploreCursor(cursorKey, "u1", exploreFeedCursor{SnapshotAt: now, Phase: 2}, now)
	if got, err := openExploreCursor(cursorKey, "u1", tok, now); err != nil || got.Phase != 2 {
		t.Fatalf("got %+v err %v, want phase 2", got, err)
	}
	old := cursor.EncodePayloadAt(cursorKey, exploreFeedBinding("u1"), []byte(`{"at":"2026-12-07T10:00:00Z"}`), now)
	if got, err := openExploreCursor(cursorKey, "u1", old, now); err != nil || got.Phase != 0 {
		t.Fatalf("got %+v err %v, want phase 0", got, err)
	}
	for _, p := range []string{"3", "-1"} {
		bad := cursor.EncodePayloadAt(cursorKey, exploreFeedBinding("u1"), []byte(`{"at":"2026-12-07T10:00:00Z","p":`+p+`}`), now)
		if _, err := openExploreCursor(cursorKey, "u1", bad, now); err == nil {
			t.Fatalf("phase %s accepted", p)
		}
	}
}
