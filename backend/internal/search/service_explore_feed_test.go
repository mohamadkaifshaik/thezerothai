package search

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

const (
	srcFollowing   = searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING
	srcViral       = searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL
	srcRecommended = searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED
)

// feedReader adds the reads ExploreFeed uses to fakeReader: ByMediaFeed clamped to 50 like the real reader (so the window
// pages with Window.Before), ByAuthors over a newest-first fixture (clamped to 50, isReply == false), and GetMany.
type feedReader struct {
	*fakeReader
	// all is the ByAuthors / GetMany fixture, newest first.
	all          []*posts.Post
	authorsCalls [][]string
	authorsWins  []posts.Window
}

func (f *feedReader) ByMediaFeed(ctx context.Context, w posts.Window, limit int) ([]*posts.Post, error) {
	return f.fakeReader.ByMediaFeed(ctx, w, min(max(limit, 1), 50))
}

func (f *feedReader) ByAuthors(_ context.Context, ids []string, w posts.Window, limit int) ([]*posts.Post, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.authorsCalls = append(f.authorsCalls, slices.Clone(ids))
	f.authorsWins = append(f.authorsWins, w)
	if len(ids) > posts.MaxByAuthors {
		return nil, fmt.Errorf("ByAuthors: %d ids, max %d", len(ids), posts.MaxByAuthors)
	}
	if f.err != nil {
		return nil, f.err
	}
	var rows []*posts.Post
	for _, p := range f.all {
		if slices.Contains(ids, p.AuthorID) && !p.IsReply {
			rows = append(rows, p)
		}
	}
	return windowOf(rows, w, min(max(limit, 1), 50)), nil
}

func (f *feedReader) GetMany(_ context.Context, ids []string) (map[string]*posts.Post, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	out := map[string]*posts.Post{}
	for _, p := range append(slices.Clone(f.media), f.all...) {
		if slices.Contains(ids, p.ID) {
			out[p.ID] = p
		}
	}
	return out, nil
}

func (f *feedReader) reads() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.mediaCalls) + len(f.authorsCalls)
}

func (f *feedReader) setMedia(ps []*posts.Post) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.media = ps
}

// fakeSignals is AffinitySignals over fixed lists.
type fakeSignals struct {
	mu                sync.Mutex
	liked, bookmarked []*posts.Post
	err               error
	calls             int
	likes, bookmarks  int
}

func (s *fakeSignals) Recent(_ context.Context, _ string, likes, bookmarks int) ([]*posts.Post, []*posts.Post, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.calls++
	s.likes, s.bookmarks = likes, bookmarks
	if s.err != nil {
		return nil, nil, s.err
	}
	return s.liked, s.bookmarked, nil
}

func (s *fakeSignals) count() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.calls
}

// efRig is one ExploreFeed service over fakes: the window fixture in reader.media, ByAuthors over reader.all.
type efRig struct {
	*rig
	fr      *feedReader
	signals *fakeSignals
	hidden  *memHidden
	deps    PostsDeps
	fl      flagMap
	noSig   bool // wire nil Signals
	noHid   bool // wire nil Hidden
	reverse bool // WithExploreFeed before WithPosts
}

type efOpt func(*efRig)

// ef adapts a rigOpt (withSnap, withProtected, withAuthorStatus, withoutFlag, ...) to the ExploreFeed rig.
func ef(o rigOpt) efOpt { return func(r *efRig) { o(r.rig, &r.deps, r.fl) } }

func newEFRig(window, all []*posts.Post, opts ...efOpt) *efRig {
	base := &rig{graph: &fakeGraph{snap: snapshot()}, viewer: &fakeViewer{}, authors: newStatusDir(), clock: t0}
	fr := &feedReader{fakeReader: &fakeReader{media: window}, all: all}
	base.reader = fr.fakeReader
	r := &efRig{rig: base, fr: fr, signals: &fakeSignals{}, hidden: &memHidden{}, fl: flagMap{FlagSearch: true, FlagExploreFeed: true}}
	r.deps = PostsDeps{Posts: fr, Graph: base.graph, Viewer: base.viewer, Authors: base.authors, CursorKey: testKey, Now: base.now}
	for _, o := range opts {
		o(r)
	}
	d := ExploreFeedDeps{Signals: r.signals, Hidden: r.hidden}
	if r.noSig {
		d.Signals = nil
	}
	if r.noHid {
		d.Hidden = nil
	}
	if r.reverse {
		r.svc = New(r.fl, WithExploreFeed(d), WithPosts(r.deps))
	} else {
		r.svc = New(r.fl, WithPosts(r.deps), WithExploreFeed(d))
	}
	return r
}

func liking(ps ...*posts.Post) efOpt { return func(r *efRig) { r.signals.liked = ps } }

func efFollowing(uids ...string) efOpt {
	return func(r *efRig) {
		r.graph.snap.RecentFollowing = uids
		for _, u := range uids {
			r.graph.snap.Following[u] = true
		}
	}
}

func hiding(ids ...string) efOpt {
	return func(r *efRig) {
		for _, id := range ids {
			_ = r.hidden.Add(context.Background(), "u1", HiddenPost{PostID: id, AuthorID: "?", CreatedAt: t0})
		}
	}
}

// media builds the n-th media post (newer for a larger n) by author, with likes.
func efMedia(n int, author string, likes int64) *posts.Post {
	return mkPost(n, author, withMediaOwn, func(p *posts.Post) { p.LikeCount = likes })
}

func feedPage(t *testing.T, r *efRig, uid string, size int32, token string) *searchv1.ExploreFeedResponse {
	t.Helper()
	resp, err := r.svc.ExploreFeed(context.Background(), uid, size, token)
	if err != nil {
		t.Fatalf("ExploreFeed(%q, %d): %v", uid, size, err)
	}
	return resp
}

func itemIDs(resp *searchv1.ExploreFeedResponse) []string {
	out := make([]string, 0, len(resp.GetItems()))
	for _, it := range resp.GetItems() {
		out = append(out, it.GetPost().GetPost().GetPostId())
	}
	return out
}

func itemSources(resp *searchv1.ExploreFeedResponse) map[string]searchv1.ExploreFeedSource {
	out := map[string]searchv1.ExploreFeedSource{}
	for _, it := range resp.GetItems() {
		out[it.GetPost().GetPost().GetPostId()] = it.GetSource()
	}
	return out
}

// drainFeed follows the token chain to the end; it fails on an empty page that carries a token.
func drainFeed(t *testing.T, r *efRig, uid string, size int32) ([]string, map[string]searchv1.ExploreFeedSource) {
	t.Helper()
	var all []string
	src := map[string]searchv1.ExploreFeedSource{}
	token := ""
	for pages := 0; ; pages++ {
		resp := feedPage(t, r, uid, size, token)
		all = append(all, itemIDs(resp)...)
		for id, s := range itemSources(resp) {
			src[id] = s
		}
		if len(resp.GetItems()) > int(size) {
			t.Fatalf("page of %d items, size %d", len(resp.GetItems()), size)
		}
		token = resp.GetNextPageToken()
		if token == "" {
			return all, src
		}
		if len(resp.GetItems()) == 0 {
			t.Fatalf("page %d: empty page with a token", pages)
		}
		if pages > 1000 {
			t.Fatal("the token chain never ends")
		}
	}
}

func noRepeats(t *testing.T, ids []string) {
	t.Helper()
	seen := map[string]bool{}
	for _, id := range ids {
		if seen[id] {
			t.Fatalf("post %s served twice (%d served)", id, len(ids))
		}
		seen[id] = true
	}
}

func TestExploreFeedFlagOrder(t *testing.T) {
	window := []*posts.Post{efMedia(1, "a", 1)}
	for _, tt := range []struct {
		name string
		off  []string
		want string
	}{
		{"search off", []string{FlagSearch}, FlagSearch},
		{"both off", []string{FlagSearch, FlagExploreFeed}, FlagSearch},
		{"explore_feed off", []string{FlagExploreFeed}, FlagExploreFeed},
	} {
		t.Run(tt.name, func(t *testing.T) {
			var opts []efOpt
			for _, f := range tt.off {
				opts = append(opts, ef(withoutFlag(f)))
			}
			opts = append(opts, ef(withFlag(FlagTrendingMedia)), ef(withFlag(FlagTrendingPosts)))
			r := newEFRig(window, window, opts...)
			for _, call := range []func() error{
				func() error { _, err := r.svc.ExploreFeed(context.Background(), "u1", 0, "garbage"); return err },
				func() error { return r.svc.MarkNotInterested(context.Background(), "u1", window[0].ID) },
			} {
				err := call()
				wantAPIError(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, "")
				var ae *apierr.Error
				if !errors.As(err, &ae) || ae.Metadata["feature"] != tt.want {
					t.Fatalf("err = %v, want feature=%s", err, tt.want)
				}
			}
			if r.fr.reads() != 0 || r.graph.calls.Load() != 0 || r.signals.count() != 0 || r.hidden.newest != 0 || r.hidden.adds != 0 {
				t.Fatal("a disabled call read or wrote something (flags come first)")
			}
		})
	}
}

// Without WithPosts, or with no HiddenStore, an enabled caller gets Unimplemented, in either option order.
func TestExploreFeedUnimplementedWithoutDeps(t *testing.T) {
	window := []*posts.Post{efMedia(1, "a", 1)}
	for _, tt := range []struct {
		name string
		opts []efOpt
	}{
		{"no hidden store", []efOpt{func(r *efRig) { r.noHid = true }}},
		{"no hidden store, reversed", []efOpt{func(r *efRig) { r.noHid, r.reverse = true, true }}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := newEFRig(window, window, tt.opts...)
			_, err := r.svc.ExploreFeed(context.Background(), "u1", 0, "")
			wantAPIError(t, err, connect.CodeUnimplemented, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "")
			wantAPIError(t, r.svc.MarkNotInterested(context.Background(), "u1", window[0].ID), connect.CodeUnimplemented, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "")
			if r.fr.reads() != 0 {
				t.Fatal("an unwired call read posts")
			}
		})
	}
	svc := New(flagMap{FlagSearch: true, FlagExploreFeed: true}, WithExploreFeed(ExploreFeedDeps{Hidden: &memHidden{}}))
	_, err := svc.ExploreFeed(context.Background(), "u1", 0, "")
	wantAPIError(t, err, connect.CodeUnimplemented, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED, "")

	// Reversed option order with complete deps works.
	r := newEFRig(window, window, func(r *efRig) { r.reverse = true })
	if got := itemIDs(feedPage(t, r, "u1", 0, "")); len(got) != 1 {
		t.Fatalf("reversed options: items = %v, want the one post", got)
	}
}

func TestExploreFeedNegativePageSize(t *testing.T) {
	r := newEFRig([]*posts.Post{efMedia(1, "a", 1)}, nil)
	_, err := r.svc.ExploreFeed(context.Background(), "u1", -1, "")
	wantAPIError(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "page_size")
	if r.fr.reads() != 0 || r.signals.count() != 0 {
		t.Fatal("a refused page size read something")
	}
}

func TestExploreFeedDefaultPage24(t *testing.T) {
	var window []*posts.Post
	for i := 80; i >= 1; i-- {
		window = append(window, efMedia(i, "a", int64(i)))
	}
	r := newEFRig(window, nil)
	first := feedPage(t, r, "u1", 0, "")
	if n := len(first.GetItems()); n != 24 {
		t.Fatalf("page_size 0: %d items, want 24", n)
	}
	if first.GetNextPageToken() == "" {
		t.Fatal("page_size 0: no token with 56 posts left")
	}
	if n := len(feedPage(t, r, "u1", 500, "").GetItems()); n != 50 {
		t.Fatalf("page_size 500: %d items, want 50", n)
	}
	if n := len(feedPage(t, r, "u1", 7, "").GetItems()); n != 7 {
		t.Fatalf("page_size 7: %d items, want 7", n)
	}
}

// The window is the newest 200 media posts read in pages of 50 (ByMediaFeed clamps) and cached 60 s per instance.
func TestExploreFeedWindowPagedAndCached(t *testing.T) {
	var window []*posts.Post
	for i := 260; i >= 1; i-- {
		window = append(window, efMedia(i, "a", 1))
	}
	r := newEFRig(window, nil)
	feedPage(t, r, "u1", 0, "")
	if got := r.fr.mediaCalls; len(got) != 4 {
		t.Fatalf("ByMediaFeed calls = %v, want 4 pages of 50", got)
	}
	ids, _ := drainFeed(t, r, "u1", 50)
	if len(ids) != 200 {
		t.Fatalf("served %d posts, want the 200 of the window", len(ids))
	}
	if n := len(r.fr.mediaCalls); n != 4 {
		t.Fatalf("ByMediaFeed calls after paging = %d, want 4 (cached)", n)
	}
	r.advance(61 * time.Second)
	feedPage(t, r, "u1", 0, "")
	if n := len(r.fr.mediaCalls); n != 8 {
		t.Fatalf("ByMediaFeed calls after 61 s = %d, want 8 (reloaded)", n)
	}
}

func TestExploreFeedViralRankedByScore(t *testing.T) {
	old := mkPost(10, "a", withMediaOwn, func(p *posts.Post) { p.LikeCount = 10; p.CreatedAt = t0.Add(-48 * time.Hour) })
	// tieLow and tieHigh have the same createdAt and engagement, so the same score. tieHigh carries a huge ViewCount the
	// viewer may not see: the tie must still go by id ascending (a hidden count never orders the feed).
	tieLow := mkPost(6, "e", withMediaOwn, func(p *posts.Post) { p.RepostCount = 1 })
	tieHigh := mkPost(6, "f", withMediaOwn, func(p *posts.Post) { p.LikeCount = 2; p.ViewCount = 999_999 })
	tieHigh.ID = idOf(6) + "x"
	window := []*posts.Post{
		efMedia(9, "b", 1),
		efMedia(8, "c", 5),
		efMedia(7, "d", 0),
		tieHigh,
		tieLow,
		old,
		mkPost(4, "g", withMediaOwn, func(p *posts.Post) { p.ReplyCount = 2 }),
		mkPost(3, "h", withMediaOwn, func(p *posts.Post) { p.Kind = posts.KindRepost }),                 // never a candidate
		mkPost(2, "i", withMediaOwn, func(p *posts.Post) { p.IsReply, p.Kind = true, posts.KindReply }), // never a candidate
		mkPost(1, "j"), // no media: never a candidate
	}
	r := newEFRig(window, nil)
	resp := feedPage(t, r, "u1", 50, "")
	want := slices.Clone(window[:7])
	slices.SortStableFunc(want, func(a, b *posts.Post) int {
		if sa, sb := viralScore(a, t0), viralScore(b, t0); sa != sb {
			if sa > sb {
				return -1
			}
			return 1
		}
		if a.ID < b.ID {
			return -1
		}
		return 1
	})
	var wantIDs []string
	for _, p := range want {
		wantIDs = append(wantIDs, p.ID)
	}
	if got := itemIDs(resp); !slices.Equal(got, wantIDs) {
		t.Fatalf("order = %v, want %v", got, wantIDs)
	}
	if got := itemIDs(resp); slices.Index(got, tieLow.ID) > slices.Index(got, tieHigh.ID) {
		t.Fatalf("a hidden view count broke the tie: %v", got)
	}
	for id, s := range itemSources(resp) {
		if s != srcViral {
			t.Fatalf("post %s source %v, want VIRAL only (no signals, no follows)", id, s)
		}
	}
}

func TestExploreFeedNoSignalsHasNoRecommended(t *testing.T) {
	window := []*posts.Post{efMedia(3, "a", 3), efMedia(2, "b", 0), efMedia(1, "c", 1)}
	for _, tt := range []struct {
		name string
		opts []efOpt
	}{
		{"zero likes and bookmarks", nil},
		{"signals fail", []efOpt{func(r *efRig) { r.signals.err = errors.New("boom") }}},
		{"no signals seam", []efOpt{func(r *efRig) { r.noSig = true }}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := newEFRig(window, window, tt.opts...)
			resp := feedPage(t, r, "u1", 0, "")
			if len(resp.GetItems()) != 3 || resp.GetNextPageToken() != "" {
				t.Fatalf("items = %v token %q, want the 3 viral posts and no token", itemIDs(resp), resp.GetNextPageToken())
			}
			for id, s := range itemSources(resp) {
				if s != srcViral {
					t.Fatalf("post %s source %v, want VIRAL", id, s)
				}
			}
			if n := len(r.fr.authorsCalls); n != 0 {
				t.Fatalf("ByAuthors calls = %d, want 0 (no follows, no affinity authors)", n)
			}
		})
	}
	r := newEFRig(window, window)
	feedPage(t, r, "u1", 0, "")
	if r.signals.likes != 50 || r.signals.bookmarks != 50 {
		t.Fatalf("signals asked for %d likes / %d bookmarks, want 50 / 50", r.signals.likes, r.signals.bookmarks)
	}
}

func TestExploreFeedRecommendedFromLikedAuthor(t *testing.T) {
	likedPost := efMedia(50, "fav", 0)
	window := []*posts.Post{
		likedPost, // already liked: never recommended (it is still a viral candidate)
		efMedia(40, "x", 9),
		efMedia(30, "fav", 0), // window post of the liked author
		efMedia(20, "y", 8),
	}
	// Outside the window: reached through ByAuthors(topAuthors). A text-only post never lists.
	all := append(slices.Clone(window), efMedia(5, "fav", 0), efMedia(4, "fav", 0), mkPost(3, "fav"))
	r := newEFRig(window, all, liking(likedPost))
	first := feedPage(t, r, "u1", 3, "")
	if first.GetItems()[0].GetSource() != srcRecommended {
		t.Fatalf("first item %v, want RECOMMENDED (the interleave starts with recommended)", first.GetItems()[0].GetSource())
	}
	ids, src := drainFeed(t, r, "u1", 3)
	noRepeats(t, ids)
	for _, id := range []string{idOf(30), idOf(5), idOf(4)} {
		if src[id] != srcRecommended {
			t.Fatalf("post %s source %v, want RECOMMENDED (all: %v)", id, src[id], src)
		}
	}
	for _, id := range []string{idOf(50), idOf(40), idOf(20)} {
		if src[id] != srcViral {
			t.Fatalf("post %s source %v, want VIRAL (the liked post is never recommended)", id, src[id])
		}
	}
	if len(ids) != 6 {
		t.Fatalf("served %v, want 6 posts", ids)
	}
	for _, c := range r.fr.authorsCalls {
		if !slices.Equal(c, []string{"fav"}) {
			t.Fatalf("ByAuthors calls = %v, want only the top author fav", r.fr.authorsCalls)
		}
	}
}

// Priority within a page: a post both sources would serve on this page goes to viral.
func TestExploreFeedDedupePriorityViralOverRecommended(t *testing.T) {
	likedPost := efMedia(50, "fav", 0)
	window := []*posts.Post{likedPost, efMedia(30, "fav", 0)}
	r := newEFRig(window, window, liking(likedPost))
	resp := feedPage(t, r, "u1", 50, "")
	if src := itemSources(resp); src[idOf(30)] != srcViral || len(resp.GetItems()) != 2 {
		t.Fatalf("sources = %v, want both posts once, %s VIRAL", src, idOf(30))
	}
}

func TestExploreFeedFollowingUsesRecentFollowing(t *testing.T) {
	window := []*posts.Post{efMedia(9, "f1", 5), efMedia(8, "v", 1)}
	all := []*posts.Post{
		efMedia(9, "f1", 5),
		efMedia(7, "f1", 0),
		efMedia(6, "f2", 0),
		mkPost(5, "f2"), // text only: never lists
		mkPost(4, "f1", withMediaOwn, func(p *posts.Post) { p.Kind, p.EmbeddedAuthorID = posts.KindRepost, "v" }),
		efMedia(3, "f3", 0), // followed, but not among the newest followees
	}
	r := newEFRig(window, all, efFollowing("f1", "f2"), ef(withSnap(func(s *graph.Snapshot) { s.Following["f3"] = true })))
	resp := feedPage(t, r, "u1", 50, "")
	if len(r.fr.authorsCalls) != 1 || !slices.Equal(r.fr.authorsCalls[0], []string{"f1", "f2"}) {
		t.Fatalf("ByAuthors calls = %v, want one with RecentFollowing [f1 f2]", r.fr.authorsCalls)
	}
	src := itemSources(resp)
	want := map[string]searchv1.ExploreFeedSource{idOf(9): srcFollowing, idOf(7): srcFollowing, idOf(6): srcFollowing, idOf(8): srcViral}
	if len(src) != len(want) {
		t.Fatalf("sources = %v, want %v", src, want)
	}
	for id, s := range want {
		if src[id] != s {
			t.Fatalf("post %s source %v, want %v (all %v)", id, src[id], s, src)
		}
	}
	if resp.GetNextPageToken() != "" {
		t.Fatal("token set with every source exhausted")
	}
}

func TestExploreFeedDropsHiddenInAllSources(t *testing.T) {
	likedPost := efMedia(90, "fav", 0)
	window := []*posts.Post{likedPost, efMedia(80, "v", 3), efMedia(70, "v", 2), efMedia(60, "f1", 1), efMedia(50, "fav", 0)}
	all := append(slices.Clone(window), efMedia(40, "f1", 0), efMedia(30, "fav", 0))
	r := newEFRig(window, all, liking(likedPost), efFollowing("f1"),
		hiding(idOf(80), idOf(60), idOf(30)))
	ids, _ := drainFeed(t, r, "u1", 2)
	for _, h := range []string{idOf(80), idOf(60), idOf(30)} {
		if slices.Contains(ids, h) {
			t.Fatalf("hidden post %s served: %v", h, ids)
		}
	}
	if len(ids) != 4 {
		t.Fatalf("served %v, want the 4 visible posts", ids)
	}

	// On the same instance (warm caches), a Not interested write drops the post from the next call.
	for _, victim := range []string{idOf(70), idOf(40), idOf(50)} {
		if err := r.svc.MarkNotInterested(context.Background(), "u1", victim); err != nil {
			t.Fatalf("MarkNotInterested(%s): %v", victim, err)
		}
		if err := r.svc.MarkNotInterested(context.Background(), "u1", victim); err != nil {
			t.Fatalf("MarkNotInterested twice (%s): %v", victim, err)
		}
		ids, _ = drainFeed(t, r, "u1", 50)
		if slices.Contains(ids, victim) {
			t.Fatalf("post %s served after Not interested: %v", victim, ids)
		}
	}
}

func TestExploreFeedFiltersBlockedMutedProtectedInactiveOwn(t *testing.T) {
	liked := []*posts.Post{efMedia(99, "blk", 0), efMedia(98, "prot", 0), efMedia(97, "u1", 0), efMedia(96, "gone", 0), efMedia(95, "mut", 0)}
	window := []*posts.Post{
		efMedia(90, "blk", 9), efMedia(89, "mut", 9), efMedia(88, "prot", 9), efMedia(87, "gone", 9), efMedia(86, "u1", 9),
		efMedia(85, "ok", 1),
		mkPost(84, "ok", withMediaOwn, func(p *posts.Post) { p.Kind, p.EmbeddedAuthorID = posts.KindQuote, "blk" }), // quote of a blocked author
		mkPost(83, "ok", withMediaOwn, func(p *posts.Post) { p.Moderation = posts.ModerationTakenDown }),
	}
	all := append(slices.Clone(window), liked...)
	all = append(all, efMedia(10, "blk", 0), efMedia(9, "mut", 0), efMedia(8, "prot", 0), efMedia(7, "gone", 0), efMedia(6, "u1", 0), efMedia(5, "fol", 0))
	r := newEFRig(window, all,
		liking(liked...),
		efFollowing("mut", "fol"),
		ef(withSnap(func(s *graph.Snapshot) { s.Blocked["blk"] = true; s.Muted["mut"] = true })),
		ef(withProtected(fakeProtected{set: protectedSet{"prot": true}})),
		ef(withAuthorStatus("gone", "suspended")),
	)
	ids, src := drainFeed(t, r, "u1", 4)
	want := []string{idOf(85), idOf(5)}
	slices.Sort(ids)
	slices.Sort(want)
	if !slices.Equal(ids, want) {
		t.Fatalf("served %v (%v), want only %v", ids, src, want)
	}
	for _, c := range r.fr.authorsCalls {
		if slices.Contains(c, "u1") {
			t.Fatalf("ByAuthors asked for the caller's own posts: %v", r.fr.authorsCalls)
		}
	}
}

// pagingFixture: 3 sources with overlaps and text-only rows. f1 is followed (80 media + 40 text posts, 10 media in the
// window), fav is liked (10 in the window, 20 older), and 120 window posts by v0..v4 with varied engagement.
func pagingFixture() (window, all []*posts.Post, liked *posts.Post) {
	n := 1000
	next := func() int { n--; return n }
	for i := 0; i < 140; i++ {
		switch {
		case i%14 == 0:
			window = append(window, efMedia(next(), "f1", int64(i%5)))
		case i%14 == 1:
			window = append(window, efMedia(next(), "fav", int64(i%3)))
		default:
			window = append(window, efMedia(next(), fmt.Sprintf("v%d", i%5), int64((i*7)%11)))
		}
	}
	all = slices.Clone(window)
	for i := 0; i < 70; i++ {
		all = append(all, efMedia(next(), "f1", 0), mkPost(next(), "f1"))
		if i < 20 {
			all = append(all, efMedia(next(), "fav", 0))
		}
	}
	return window, all, window[1]
}

func expectedPaging(window, all []*posts.Post) []string {
	set := map[string]bool{}
	for _, p := range window {
		set[p.ID] = true
	}
	for _, p := range all {
		if len(p.Media) > 0 && (p.AuthorID == "f1" || p.AuthorID == "fav") {
			set[p.ID] = true
		}
	}
	var out []string
	for id := range set {
		out = append(out, id)
	}
	slices.Sort(out)
	return out
}

func TestExploreFeedPagingNoRepeatsStableCache(t *testing.T) {
	window, all, liked := pagingFixture()
	for _, size := range []int32{1, 5, 24, 50} {
		t.Run(fmt.Sprint(size), func(t *testing.T) {
			r := newEFRig(window, all, liking(liked), efFollowing("f1"))
			ids, src := drainFeed(t, r, "u1", size)
			noRepeats(t, ids)
			got := slices.Clone(ids)
			slices.Sort(got)
			if want := expectedPaging(window, all); !slices.Equal(got, want) {
				t.Fatalf("served %d posts, want %d (nothing skipped)", len(got), len(want))
			}
			seen := map[searchv1.ExploreFeedSource]bool{}
			for _, s := range src {
				seen[s] = true
			}
			if !seen[srcFollowing] || !seen[srcViral] || !seen[srcRecommended] {
				t.Fatalf("sources seen %v, want all three", seen)
			}
		})
	}
}

func TestExploreFeedPagingSurvivesCacheRefresh(t *testing.T) {
	window, all, liked := pagingFixture()
	r := newEFRig(window, all, liking(liked), efFollowing("f1"))
	resp := feedPage(t, r, "u1", 7, "")
	token := resp.GetNextPageToken()
	before := itemIDs(resp)
	if len(before) != 7 || token == "" {
		t.Fatalf("first page %v token %q, want 7 items and a token", before, token)
	}
	// The window reloads with different counts (and some posts gone, some new).
	r.advance(61 * time.Second)
	var changed []*posts.Post
	for i, p := range window[5:] {
		q := *p
		q.LikeCount = int64((i * 13) % 17)
		q.RepostCount = int64(i % 3)
		changed = append(changed, &q)
	}
	changed = append([]*posts.Post{efMedia(5000, "v9", 50)}, changed...)
	r.fr.setMedia(changed)
	var after []string
	afterSrc := map[searchv1.ExploreFeedSource]int{}
	for pages := 0; token != ""; pages++ {
		next := feedPage(t, r, "u1", 7, token)
		if next.GetNextPageToken() == token {
			t.Fatal("the token did not advance")
		}
		if next.GetNextPageToken() != "" && len(next.GetItems()) == 0 {
			t.Fatal("empty page with a token")
		}
		after = append(after, itemIDs(next)...)
		for _, s := range itemSources(next) {
			afterSrc[s]++
		}
		token = next.GetNextPageToken()
		if pages > 1000 {
			t.Fatal("the token chain never ends")
		}
	}
	// Items keep coming after the refresh, from the reloaded window (viral) and from following.
	if afterSrc[srcViral] == 0 || afterSrc[srcFollowing] == 0 {
		t.Fatalf("after the refresh: %d items by source %v, want viral and following items", len(after), afterSrc)
	}
	// Following does not depend on the window: every f1 media post not served before the refresh is served after it.
	servedBefore := map[string]bool{}
	for _, id := range before {
		servedBefore[id] = true
	}
	for _, p := range all {
		if p.AuthorID == "f1" && len(p.Media) > 0 && !servedBefore[p.ID] && !slices.Contains(after, p.ID) {
			t.Fatalf("followee post %s never served after the refresh (%d served)", p.ID, len(after))
		}
	}
}

func TestExploreFeedAllEmptyReturnsEmptyNoToken(t *testing.T) {
	for _, tt := range []struct {
		name   string
		window []*posts.Post
		opts   []efOpt
	}{
		{"nothing anywhere", nil, []efOpt{efFollowing("f1"), liking(efMedia(1, "fav", 0))}},
		{"every source fails", []*posts.Post{efMedia(3, "v", 1)}, []efOpt{efFollowing("f1"), liking(efMedia(1, "fav", 0)), func(r *efRig) {
			r.fr.err = errors.New("boom")
			r.signals.err = errors.New("boom")
		}}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := newEFRig(tt.window, tt.window, tt.opts...)
			resp := feedPage(t, r, "u1", 0, "")
			if len(resp.GetItems()) != 0 || resp.GetNextPageToken() != "" {
				t.Fatalf("items %v token %q, want an empty page and no token", itemIDs(resp), resp.GetNextPageToken())
			}
		})
	}
}

// textRun is count text-only posts by author, numbered down from top (newest first).
func textRun(top, count int, author string) []*posts.Post {
	out := make([]*posts.Post, 0, count)
	for i := 0; i < count; i++ {
		out = append(out, mkPost(top-i, author))
	}
	return out
}

// A long run of text-only followee posts (more than one call's first 3 reads) before a media post: the call keeps reading
// following and serves the media post; no step is an empty page with a token.
func TestExploreFeedFollowingLongTextRunServesMedia(t *testing.T) {
	all := append(textRun(2000, 160, "f1"), efMedia(100, "f1", 0))
	r := newEFRig(nil, all, efFollowing("f1"))
	ids, src := drainFeed(t, r, "u1", 24)
	if !slices.Equal(ids, []string{idOf(100)}) || src[idOf(100)] != srcFollowing {
		t.Fatalf("served %v (%v), want the one media post as FOLLOWING", ids, src)
	}
}

// A muted followee still among the newest followees fills whole reads that the per-viewer filter drops: no step is an
// empty page with a token, and the older visible followee post is served.
func TestExploreFeedFollowingFilteredRunNoEmptyTokenPage(t *testing.T) {
	var all []*posts.Post
	for i := 0; i < 60; i++ {
		all = append(all, efMedia(2000-i, "mut", 0))
	}
	all = append(all, efMedia(100, "ok", 0))
	r := newEFRig(nil, all, efFollowing("mut", "ok"), ef(withSnap(func(s *graph.Snapshot) { s.Muted["mut"] = true })))
	ids, _ := drainFeed(t, r, "u1", 24)
	if !slices.Equal(ids, []string{idOf(100)}) {
		t.Fatalf("served %v, want only the visible followee post", ids)
	}
}

// More than the hard read bound (10 reads, 500 rows) of non-candidate followee rows: the feed ends (empty page, no token).
func TestExploreFeedFollowingHardBoundEndsFeed(t *testing.T) {
	all := append(textRun(5000, 520, "f1"), efMedia(100, "f1", 0))
	r := newEFRig(nil, all, efFollowing("f1"))
	resp := feedPage(t, r, "u1", 0, "")
	if len(resp.GetItems()) != 0 || resp.GetNextPageToken() != "" {
		t.Fatalf("items %v token %q, want an empty page and no token", itemIDs(resp), resp.GetNextPageToken())
	}
	if n := len(r.fr.authorsCalls); n != 10 {
		t.Fatalf("ByAuthors calls = %d, want the hard bound of 10", n)
	}
}

func TestExploreFeedBadTokenBeforeRead(t *testing.T) {
	window := []*posts.Post{efMedia(3, "v", 1), efMedia(2, "v", 1), efMedia(1, "v", 1)}
	r := newEFRig(window, window, efFollowing("f1"), liking(window[0]))
	other := feedPage(t, r, "u2", 1, "").GetNextPageToken()
	mine := feedPage(t, r, "u1", 1, "").GetNextPageToken()
	if other == "" || mine == "" {
		t.Fatal("setup: no token")
	}
	mediaTok := cursor.EncodeAt(testKey, mediaFeedBinding("u1"), cursor.Cursor{CreatedAt: t0, DocID: idOf(2)}, t0)
	zeroSnap := sealExploreCursor(testKey, "u1", exploreFeedCursor{}, t0)
	for name, tok := range map[string]string{"garbage": "garbage", "another caller": other, "ExploreMedia": mediaTok, "zero snapshot": zeroSnap} {
		t.Run(name, func(t *testing.T) {
			reads, sig, hid, g := r.fr.reads(), r.signals.count(), r.hidden.newest, r.graph.calls.Load()
			_, err := r.svc.ExploreFeed(context.Background(), "u1", 0, tok)
			wantAPIError(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "page_token")
			if r.fr.reads() != reads || r.signals.count() != sig || r.hidden.newest != hid || r.graph.calls.Load() != g {
				t.Fatal("a bad token read something")
			}
		})
	}
	r.advance(25 * time.Hour)
	_, err := r.svc.ExploreFeed(context.Background(), "u1", 0, mine)
	wantAPIError(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, "page_token")
}

func TestExploreFeedItemSourceTags(t *testing.T) {
	likedPost := efMedia(90, "fav", 0)
	window := []*posts.Post{efMedia(80, "v", 1)}
	all := []*posts.Post{efMedia(70, "f1", 0), likedPost, efMedia(60, "fav", 0)}
	r := newEFRig(window, all, liking(likedPost), efFollowing("f1"))
	resp := feedPage(t, r, "u1", 50, "")
	want := []struct {
		id  string
		src searchv1.ExploreFeedSource
	}{{idOf(60), srcRecommended}, {idOf(80), srcViral}, {idOf(70), srcFollowing}}
	if len(resp.GetItems()) != len(want) {
		t.Fatalf("items %v, want 3", itemIDs(resp))
	}
	for i, w := range want {
		it := resp.GetItems()[i]
		if it.GetPost().GetPost().GetPostId() != w.id || it.GetSource() != w.src {
			t.Fatalf("item %d = %s %v, want %s %v", i, it.GetPost().GetPost().GetPostId(), it.GetSource(), w.id, w.src)
		}
	}
}

// failingHidden is a HiddenStore whose read fails.
type failingHidden struct{ memHidden }

func (*failingHidden) Newest(context.Context, string, int) ([]HiddenPost, error) {
	return nil, errors.New("boom")
}

// The hidden set is a drop rule: when it cannot be read the call fails (never a page that may show hidden posts).
func TestExploreFeedHiddenSetUnreadableIsError(t *testing.T) {
	window := []*posts.Post{efMedia(1, "a", 1)}
	fr := &feedReader{fakeReader: &fakeReader{media: window}, all: window}
	deps := PostsDeps{Posts: fr, Graph: &fakeGraph{snap: snapshot()}, Viewer: &fakeViewer{}, Authors: newStatusDir(), CursorKey: testKey, Now: func() time.Time { return t0 }}
	svc := New(flagMap{FlagSearch: true, FlagExploreFeed: true}, WithPosts(deps), WithExploreFeed(ExploreFeedDeps{Hidden: &failingHidden{}}))
	resp, err := svc.ExploreFeed(context.Background(), "u1", 0, "")
	if err == nil || resp != nil {
		t.Fatalf("resp %v err %v, want an error and no page", resp, err)
	}
}

// Small pages continue the recommended, viral, following cycle across pages (the phase is in the token), so following
// is served interleaved from the start, not after the other sources run out; nothing repeats or is skipped.
func TestExploreFeedSmallPagesInterleaveFollowing(t *testing.T) {
	window, all, liked := pagingFixture()
	for _, size := range []int32{1, 2} {
		t.Run(fmt.Sprint(size), func(t *testing.T) {
			r := newEFRig(window, all, liking(liked), efFollowing("f1"))
			ids, src := drainFeed(t, r, "u1", size)
			noRepeats(t, ids)
			got := slices.Clone(ids)
			slices.Sort(got)
			if want := expectedPaging(window, all); !slices.Equal(got, want) {
				t.Fatalf("served %d posts, want %d (nothing skipped)", len(got), len(want))
			}
			want := []searchv1.ExploreFeedSource{srcRecommended, srcViral, srcFollowing}
			for i := 0; i < 9; i++ {
				if s := src[ids[i]]; s != want[i%3] {
					var head []searchv1.ExploreFeedSource
					for _, id := range ids[:9] {
						head = append(head, src[id])
					}
					t.Fatalf("item %d source %v, want the R,V,F cycle (first 9: %v)", i, s, head)
				}
			}
		})
	}
}

// One page reads the caller's graph snapshot once: the per-viewer filter reuses the one read for the followees.
func TestExploreFeedReadsGraphSnapshotOnce(t *testing.T) {
	window, all, liked := pagingFixture()
	r := newEFRig(window, all, liking(liked), efFollowing("f1"))
	before := r.graph.calls.Load()
	if resp := feedPage(t, r, "u1", 24, ""); len(resp.GetItems()) == 0 {
		t.Fatal("setup: empty page")
	}
	if n := r.graph.calls.Load() - before; n != 1 {
		t.Fatalf("graph snapshot reads = %d, want 1", n)
	}
}
