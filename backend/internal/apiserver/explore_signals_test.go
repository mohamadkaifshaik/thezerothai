package apiserver

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/engagement"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

type fakeLikes struct {
	calls int
	size  int32
	page  engagement.LikesPage
	err   error
}

func (f *fakeLikes) ListLikedPosts(_ context.Context, _ string, size int32, _ string) (engagement.LikesPage, error) {
	f.calls++
	f.size = size
	return f.page, f.err
}

type fakeBookmarks struct {
	engagement.Bookmarks
	calls int
	size  int32
	page  engagement.BookmarkPage
	err   error
}

func (f *fakeBookmarks) ListBookmarks(_ context.Context, _ string, size int32, _ string) (engagement.BookmarkPage, error) {
	f.calls++
	f.size = size
	return f.page, f.err
}

type flagSet map[string]bool

func (f flagSet) Enabled(_, name string) bool { return f[name] }

func newSignalsRig(on ...string) (*exploreSignals, *fakeLikes, *fakeBookmarks, *time.Time) {
	fl := flagSet{}
	for _, n := range on {
		fl[n] = true
	}
	l := &fakeLikes{page: engagement.LikesPage{Posts: []*posts.Post{{ID: "l1"}, {ID: "l2"}}}}
	b := &fakeBookmarks{page: engagement.BookmarkPage{Rows: []engagement.BookmarkRow{{Post: &posts.Post{ID: "b1"}}}}}
	now := time.Unix(1000, 0)
	s := newExploreSignals(l, b, fl)
	s.now = func() time.Time { return now }
	return s, l, b, &now
}

func ids(ps []*posts.Post) []string {
	var out []string
	for _, p := range ps {
		out = append(out, p.ID)
	}
	return out
}

func TestExploreSignals_ReturnsPostsAndCapsPageSize(t *testing.T) {
	s, l, b, _ := newSignalsRig(engagement.LikesListFlagName, engagement.BookmarksFlagName)
	liked, marked, err := s.Recent(context.Background(), "u", 80, 10)
	if err != nil {
		t.Fatal(err)
	}
	if got := ids(liked); len(got) != 2 || got[0] != "l1" {
		t.Fatalf("liked = %v", got)
	}
	if got := ids(marked); len(got) != 1 || got[0] != "b1" {
		t.Fatalf("bookmarked = %v", got)
	}
	if l.size != 50 || b.size != 10 {
		t.Fatalf("page sizes = %d, %d; want 50 (capped), 10", l.size, b.size)
	}
}

func TestExploreSignals_CachesPerUidFor60s(t *testing.T) {
	s, l, b, now := newSignalsRig(engagement.LikesListFlagName, engagement.BookmarksFlagName)
	ctx := context.Background()
	for i := 0; i < 3; i++ {
		if _, _, err := s.Recent(ctx, "u", 20, 20); err != nil {
			t.Fatal(err)
		}
	}
	if l.calls != 1 || b.calls != 1 {
		t.Fatalf("calls within 60 s = %d, %d; want 1, 1", l.calls, b.calls)
	}
	if _, _, err := s.Recent(ctx, "other", 20, 20); err != nil || l.calls != 2 {
		t.Fatalf("another uid must miss the cache: calls=%d err=%v", l.calls, err)
	}
	*now = now.Add(61 * time.Second)
	if _, _, err := s.Recent(ctx, "u", 20, 20); err != nil || l.calls != 3 || b.calls != 3 {
		t.Fatalf("after 61 s: calls = %d, %d err=%v; want 3, 3", l.calls, b.calls, err)
	}
}

func TestExploreSignals_FlagOffHalfIsEmptyAndNotRead(t *testing.T) {
	s, l, b, _ := newSignalsRig(engagement.BookmarksFlagName) // likes_list off
	liked, marked, err := s.Recent(context.Background(), "u", 20, 20)
	if err != nil {
		t.Fatal(err)
	}
	if len(liked) != 0 || l.calls != 0 {
		t.Fatalf("likes_list off: liked=%v calls=%d; want empty, no read", ids(liked), l.calls)
	}
	if len(marked) != 1 || b.calls != 1 {
		t.Fatalf("bookmarks on: marked=%v calls=%d", ids(marked), b.calls)
	}
	s, l, b, _ = newSignalsRig(engagement.LikesListFlagName) // bookmarks off
	liked, marked, err = s.Recent(context.Background(), "u", 20, 20)
	if err != nil || len(liked) != 2 || len(marked) != 0 || b.calls != 0 {
		t.Fatalf("bookmarks off: liked=%v marked=%v calls=%d err=%v", ids(liked), ids(marked), b.calls, err)
	}
}

func TestExploreSignals_ErrorPassesThroughWithoutPartialResult(t *testing.T) {
	boom := errors.New("boom")
	s, _, b, _ := newSignalsRig(engagement.LikesListFlagName, engagement.BookmarksFlagName)
	b.err = boom
	liked, marked, err := s.Recent(context.Background(), "u", 20, 20)
	if !errors.Is(err, boom) || liked != nil || marked != nil {
		t.Fatalf("got liked=%v marked=%v err=%v; want nil, nil, boom", liked, marked, err)
	}
	// A failure is not cached.
	b.err = nil
	if _, _, err := s.Recent(context.Background(), "u", 20, 20); err != nil || b.calls != 2 {
		t.Fatalf("retry after error: calls=%d err=%v", b.calls, err)
	}
}

func TestExploreSignals_CacheIsBounded(t *testing.T) {
	s, _, _, _ := newSignalsRig(engagement.LikesListFlagName, engagement.BookmarksFlagName)
	for i := 0; i < exploreSignalsMaxEntries*2; i++ {
		if _, _, err := s.Recent(context.Background(), "u"+time.Duration(i).String(), 20, 20); err != nil {
			t.Fatal(err)
		}
	}
	s.mu.Lock()
	n := len(s.m)
	s.mu.Unlock()
	if n > exploreSignalsMaxEntries {
		t.Fatalf("cache holds %d entries, cap %d", n, exploreSignalsMaxEntries)
	}
}
