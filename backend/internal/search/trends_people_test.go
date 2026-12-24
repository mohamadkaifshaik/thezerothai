package search

import (
	"context"
	"errors"
	"fmt"
	"testing"
	"time"

	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func docOf(at time.Time, backlog bool, tags ...string) *TrendsDoc {
	d := &TrendsDoc{ComputedAt: at, Backlog: backlog, Watermark: Watermark{At: ago(24 * time.Hour)}}
	for i, tag := range tags {
		d.Items = append(d.Items, TrendItem{Tag: tag, Posts: int64(100 - i), Authors: 9})
	}
	return d
}

// The sweep notes where each tag stood in the list before it, counted without the tags that are hidden now.
func TestRefresh_PlaceInTheListBefore(t *testing.T) {
	t.Parallel()
	for _, tc := range []struct {
		name   string
		prev   *TrendsDoc
		hidden []string
		before bool
		want   int32
	}{
		{"third the day before", docOf(ago(24*time.Hour), false, "x", "y", "launch"), nil, true, 3},
		{"a hidden tag leaves no gap", docOf(ago(24*time.Hour), false, "x", "y", "launch"), []string{"x"}, true, 2},
		{"new today", docOf(ago(24*time.Hour), false, "x", "y"), nil, true, 0},
		{"no list before", nil, nil, false, 0},
		{"the run before was cut short", docOf(ago(time.Hour), true, "launch"), nil, false, 0},
		{"the list before is too old", docOf(ago(50*time.Hour), false, "launch"), nil, false, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			h := newHarness(t, true, nil)
			h.store.doc, h.store.hidden = tc.prev, tc.hidden
			h.scan.posts = launchPosts()
			if _, err := h.run(t); err != nil {
				t.Fatal(err)
			}
			got := h.items()
			if len(got) != 1 || got[0].Tag != "launch" {
				t.Fatalf("items = %+v", got)
			}
			if h.store.doc.HasBefore != tc.before || got[0].Before != tc.want {
				t.Errorf("before = %v %d, want %v %d", h.store.doc.HasBefore, got[0].Before, tc.before, tc.want)
			}
		})
	}
}

func TestTrends_SaysThePlaceBefore(t *testing.T) {
	t.Parallel()
	doc := sampleDoc()
	doc.Items[0].Before = 9
	svc := trendsSvc(t, &fakeTrendsStore{doc: doc}, &fakeClock{t: trendsT0})
	got, _ := svc.Trends(context.Background(), "u1", 2, "")
	if got.Trends[0].PreviousRank != nil {
		t.Error("a place is given though there was no list before")
	}
	doc.HasBefore = true
	svc = trendsSvc(t, &fakeTrendsStore{doc: doc}, &fakeClock{t: trendsT0})
	got, _ = svc.Trends(context.Background(), "u1", 2, "")
	if got.Trends[0].PreviousRank == nil || got.Trends[0].GetPreviousRank() != 9 {
		t.Errorf("first = %v, want 9", got.Trends[0].PreviousRank)
	}
	if got.Trends[1].PreviousRank == nil || got.Trends[1].GetPreviousRank() != 0 {
		t.Errorf("second = %v, want 0 for a new tag", got.Trends[1].PreviousRank)
	}
}

// fakeTagged is the posts of each tag, newest first.
type fakeTagged struct {
	byTag map[string][]*posts.Post
	err   error
	calls chan string
}

func (f *fakeTagged) ByHashtag(_ context.Context, tag string, _ posts.Window, limit int) ([]*posts.Post, error) {
	f.calls <- tag
	if f.err != nil {
		return nil, f.err
	}
	return f.byTag[tag][:min(limit, len(f.byTag[tag]))], nil
}

type trendGraph struct {
	graph.Reader
	snap graph.Snapshot
	err  error
	asks int
}

func (g *trendGraph) Snapshot(context.Context, string) (graph.Snapshot, error) {
	g.asks++
	return g.snap, g.err
}

type peopleEnv struct {
	svc   *service
	src   *fakeTagged
	graph *trendGraph
	prot  *trendsFakeProtected
	dir   *fakeAuthors
	clk   *fakeClock
}

// newPeopleEnv: launch was used by a (twice), b, c and d, newest first.
func newPeopleEnv(t *testing.T) *peopleEnv {
	t.Helper()
	e := &peopleEnv{
		src: &fakeTagged{calls: make(chan string, 200), byTag: map[string][]*posts.Post{"launch": {
			post(9, "a", ago(time.Minute), "launch"), post(8, "a", ago(2*time.Minute), "launch"), post(7, "b", ago(3*time.Minute), "launch"),
			post(6, "c", ago(4*time.Minute), "launch"), post(5, "d", ago(5*time.Minute), "launch"),
		}}},
		graph: &trendGraph{}, prot: &trendsFakeProtected{set: map[string]bool{}}, dir: newFakeAuthors(), clk: &fakeClock{t: trendsT0},
	}
	reg := flags.NewRegistry(flags.Spec{Name: FlagTrends, Mode: flags.On})
	e.svc = New(reg, WithTrends(&fakeTrendsStore{doc: sampleDoc()}, e.clk.now),
		WithTrendsPeople(TrendsPeopleDeps{Posts: e.src, Protected: e.prot, Authors: e.dir, Graph: e.graph})).(*service)
	return e
}

func (e *peopleEnv) get(t *testing.T, prefix string) *searchv1.GetTrendsResponse {
	t.Helper()
	got, err := e.svc.Trends(context.Background(), "u1", 0, prefix)
	if err != nil {
		t.Fatal(err)
	}
	return got
}

func peopleOf(tr *searchv1.Trend) string {
	var ids []string
	for _, p := range tr.People {
		ids = append(ids, p.UserId)
	}
	return fmt.Sprint(ids)
}

func TestTrends_People(t *testing.T) {
	t.Parallel()
	for name, tc := range map[string]struct {
		set  func(*peopleEnv)
		want string
	}{
		"the newest three, each once": {func(*peopleEnv) {}, "[a b c]"},
		"blocked":                     {func(e *peopleEnv) { e.graph.snap.Blocked = map[string]bool{"a": true} }, "[b c d]"},
		"blocked by":                  {func(e *peopleEnv) { e.graph.snap.BlockedBy = map[string]bool{"b": true} }, "[a c d]"},
		"muted":                       {func(e *peopleEnv) { e.graph.snap.Muted = map[string]bool{"a": true, "b": true} }, "[c d]"},
		"too many blockers":           {func(e *peopleEnv) { e.graph.snap.BlockedByOverflow = true }, "[]"},
		"no graph":                    {func(e *peopleEnv) { e.graph.err = errors.New("down") }, "[]"},
		"protected":                   {func(e *peopleEnv) { e.prot.set["a"] = true }, "[b c d]"},
		"no protected set":            {func(e *peopleEnv) { e.prot.err = errors.New("down") }, "[]"},
		"gone or suspended":           {func(e *peopleEnv) { e.dir.absent["c"] = true }, "[a b d]"},
		"no posts":                    {func(e *peopleEnv) { e.src.err = errors.New("down") }, "[]"},
		"a hidden post":               {func(e *peopleEnv) { e.src.byTag["launch"][2].Moderation = posts.ModerationTakenDown }, "[a c d]"},
		"a private community":         {func(e *peopleEnv) { e.src.byTag["launch"][3].PrivateCommunityID = "1" }, "[a b d]"},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			e := newPeopleEnv(t)
			tc.set(e)
			got := e.get(t, "")
			if len(got.Trends) != 5 {
				t.Fatalf("trends = %v: the list must not depend on the people", tags(got))
			}
			if p := peopleOf(got.Trends[0]); p != tc.want {
				t.Errorf("people = %s, want %s", p, tc.want)
			}
			if len(got.Trends[1].People) != 0 {
				t.Errorf("lakers = %s, want nobody", peopleOf(got.Trends[1]))
			}
		})
	}
}

// The posts are read once an hour, the profiles with each copy of the list; a typed prefix asks for nobody.
func TestTrends_PeopleReads(t *testing.T) {
	t.Parallel()
	e := newPeopleEnv(t)
	if got := e.get(t, "la"); len(got.Trends[0].People) != 0 || e.graph.asks != 0 {
		t.Error("a typed prefix got people")
	}
	n := len(e.src.calls)
	if n != 5 {
		t.Fatalf("post reads = %d, want one per tag", n)
	}
	e.get(t, "")
	e.clk.advance(trendsCacheTTL + time.Second)
	e.dir.absent["a"] = true
	if p := peopleOf(e.get(t, "").Trends[0]); p != "[b c d]" {
		t.Errorf("after an account went: %s", p)
	}
	if len(e.src.calls) != n {
		t.Errorf("post reads grew to %d within the hour", len(e.src.calls))
	}
	e.clk.advance(trendPeopleTTL)
	e.get(t, "")
	if len(e.src.calls) != 2*n {
		t.Errorf("post reads = %d after an hour, want %d", len(e.src.calls), 2*n)
	}
}
