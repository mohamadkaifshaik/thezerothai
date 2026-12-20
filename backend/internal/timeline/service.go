package timeline

import (
	"context"
	"fmt"
	"log/slog"
	"sort"
	"time"

	"golang.org/x/sync/errgroup"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	timelinev1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/timeline/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/ids"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
)

// chunkConcurrency bounds one request's in-flight chunk queries (decision 2). The instance-wide budget is
// Deps.MaxChunkReads; 16 keeps a 5,000-following cold open near 11 round trips instead of 42.
const chunkConcurrency = 16

// userFirstPageMax is the largest page the Posts-tab author-recent entry serves.
const userFirstPageMax = posts.MaxRecent

// log fields. Counts, enums and booleans only: never ids, handles, text or tokens.
const (
	fieldOp        = "timeline_op"
	fieldMode      = "timeline_mode"
	fieldChunks    = "timeline_chunks"
	fieldRefills   = "timeline_refills"
	fieldFromCache = "authors_from_cache"
	fieldCacheHit  = "timeline_cache_hit"
	fieldReturned  = "items_returned"
	fieldFiltered  = "items_filtered"
	fieldGap       = "gap"
	fieldClamped   = "since_clamped"
	fieldPageSize  = "page_size"
	fieldTab       = "tab" // the effective profile tab (posts|replies|media|reposts), or tabUnknownLog
	opHome         = "home"
	opUser         = "user"
)

// ProfileTabsFlagName is the wire name of FEATURE_PROFILE_TABS. GetUserTimeline with tab MEDIA or REPOSTS
// needs it on for the caller; Posts and Replies stay ungated. The name is repeated here, not imported from another
// module, because timeline may name only the posts, graph and identity seams. The flag must stay off in a project until
// the two composite indexes are READY there and `opsctl backfill-has-media` has run
// section 13): Firestore, unlike the emulator, refuses the tab queries without them.
const ProfileTabsFlagName = "profile_tabs"

// FeedExplainerFlagName is the wire name of FEATURE_FEED_EXPLAINER (repeated here, like ProfileTabsFlagName, so
// timeline stays within its posts seam allowlist).
const FeedExplainerFlagName = "feed_explainer"

// chunkWorkerOp names the per-chunk author queries in Error Reporting.
const chunkWorkerOp = "timeline/chunk_worker"

// tabUnknownLog is the fieldTab value of a call whose tab number this build does not know. A constant, never the
// number: the field is a closed set of values so the log stays free of client-chosen data.
const tabUnknownLog = "unknown"

// home implements GetHomeTimeline. It reads the caller's graph (cached 60 s) and one query
// per 30 uncovered authors, each returning at most k = ceil(2p/C') docs.
func (s *Server) home(ctx context.Context, uid string, req *timelinev1.GetHomeTimelineRequest) (*timelinev1.GetHomeTimelineResponse, error) {
	start := s.now()
	limit := limits.ClampPageSize(req.GetPageSize())
	f := homeFeed(uid)
	tok, err := s.codec.parseRev(f, req.GetSinceToken(), req.GetPageToken())
	if err != nil {
		return nil, err
	}
	md := tok.mode()
	logger.SetRequestField(ctx, fieldOp, opHome)
	logger.SetRequestField(ctx, fieldMode, string(md))
	logger.SetRequestField(ctx, fieldPageSize, limit)
	if tok.Reached {
		return &timelinev1.GetHomeTimelineResponse{}, nil
	}

	snap, err := s.deps.Graph.Snapshot(ctx, uid)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("timeline: caller graph: %w", err), uid)
	}
	authors := homeAuthors(uid, snap)
	// A since_token only knows the authors Home had when it was issued: a newly muted or blocked author leaves rows
	// the client still holds (its hide is in memory only and is lost on restart), and a new followee has older posts
	// it never saw. Retire the token, as lists do, so the client reads Home again from the first page; tokens from
	// before the fingerprint existed carry none and are retired once.
	rev := authorsRev(authors)
	if tok.Since != nil && tok.SinceRev != rev {
		return nil, apierr.Validation(fieldSince, "since_token is invalid or expired")
	}
	// The graph is read first: the removal log answers for exactly the authors this feed shows.
	removed, err := s.removedIDs(ctx, tok, authors)
	if err != nil {
		return nil, err
	}

	res, err := s.homeSources(ctx, authors, tok, limit, start)
	if err != nil {
		return nil, err
	}
	// Defence in depth: authors were removed before querying, but a stale cached entry or a replayed own write
	// must never surface a blocked or muted author's post. The caller's own posts are always kept.
	// A REPOST of a protected author the caller does not follow is dropped, a QUOTE of one is stripped
	// (audienceFilter), per viewer and after the author-recent entries, so a shared cache never leaks.
	af := s.newAudienceFilter(ctx, uid, snap)
	keep := func(p *posts.Post) bool {
		return offFeed(p) && (p.AuthorID == uid || allowedAuthor(snap, p.AuthorID)) && embedAllowed(snap, uid, p) && af.keep(p)
	}
	page := Merge(res.sources, limit, keep)
	if err := af.finish(); err != nil {
		return nil, err
	}
	// Author status (F-03) on the cut page; the tokens below stay on the raw window.
	items, err := s.activeOnly(ctx, uid, page.Items, af.embed)
	if err != nil {
		return nil, err
	}

	views := s.toViews(ctx, uid, snap.Following, nil, items, af.embed)
	s.applyFeedReason(uid, views, items, snap.Following, postsv1.FeedReason_FEED_REASON_FOLLOWED)
	out := &timelinev1.GetHomeTimelineResponse{Posts: views, RemovedIds: removed}
	it := s.tokensRev(f, md, tok, page, res.entries, start, rev)
	out.SinceToken, out.NextPageToken, out.GapPageToken = it.since, it.next, it.gap
	logger.SetRequestField(ctx, fieldClamped, it.clamped)
	logger.SetRequestField(ctx, fieldChunks, res.chunks)
	logger.SetRequestField(ctx, fieldRefills, res.refills)
	logger.SetRequestField(ctx, fieldFromCache, res.fromHit)
	logger.SetRequestField(ctx, fieldReturned, len(items))
	logger.SetRequestField(ctx, fieldFiltered, page.Filtered+len(page.Items)-len(items))
	logger.SetRequestField(ctx, fieldGap, out.GetGapPageToken() != "")
	return out, nil
}

type homeSourcesResult struct {
	sources []Source
	entries []time.Time
	fromHit int
	chunks  int
	refills int
}

// homeSources reads what the window needs: covered authors from author-recent, the rest in chunks of
// 30 with at most chunkConcurrency queries in flight, then up to maxRefillRounds refills of the chunks that would
// otherwise cut the page short (markRefills).
func (s *Server) homeSources(ctx context.Context, authors []string, tok request, limit int, start time.Time) (homeSourcesResult, error) {
	var out homeSourcesResult
	after, before := tok.after(), tok.Upper

	var uncovered []string
	var pseudo Source
	recents, oks := s.authorRecents(authors)
	for i, a := range authors {
		rec, ok := recents[i], oks[i]
		if !ok || !covers(rec, after) {
			uncovered = append(uncovered, a)
			continue
		}
		out.fromHit++
		out.entries = append(out.entries, rec.LoadedAt)
		pseudo.Posts = append(pseudo.Posts, inWindow(rec.Posts, before, after)...)
	}
	if out.fromHit > 0 {
		out.sources = append(out.sources, pseudo)
	}

	chunks := chunk(uncovered, posts.MaxByAuthors)
	out.chunks = len(chunks)
	if len(chunks) == 0 {
		return out, nil
	}
	// k = max(1, ceil(2p/C')) where C' counts the chunks actually queried; the repo clamps a Limit to 50, so
	// "filled" is judged against the limit really used.
	k := (2*limit + len(chunks) - 1) / len(chunks)
	k = min(max(k, 1), posts.MaxLimit)

	w := tok.window()
	cs := make([]chunkState, len(chunks))
	for i, c := range chunks {
		cs[i] = chunkState{authors: c, need: true, k: k}
	}
	if err := s.readChunks(ctx, cs, w); err != nil {
		return out, err
	}
	// Refill: a chunk whose last item is newer than the page's cut may hide posts that belong on the page. At a
	// large following count k is 1 or 2, so without this the exact-prefix bound cuts the page to a post or two.
	for round := 0; round < maxRefillRounds; round++ {
		n := markRefills(cs, out.sources, limit)
		if n == 0 {
			break
		}
		rk := min(max((2*limit+n-1)/n, minRefillK), posts.MaxLimit)
		for i := range cs {
			cs[i].k = rk
		}
		out.refills += n
		if err := s.readChunks(ctx, cs, w); err != nil {
			return out, err
		}
	}
	for i := range cs {
		out.sources = append(out.sources, Source{Posts: cs[i].posts, Filled: cs[i].filled})
		if tok.mode() == modeCold && !cs[i].filled {
			s.storeChunk(cs[i].authors, cs[i].posts, start)
		}
	}
	return out, nil
}

// authorRecents looks up every author's author-recent entry: in one batched call when the posts reader supports it
// (one cache lock per batch of keys; Home looks up every followee on each request), else one AuthorRecent per author.
func (s *Server) authorRecents(authors []string) ([]posts.Recent, []bool) {
	if b, ok := s.deps.Posts.(posts.AuthorRecentBatcher); ok {
		return b.AuthorRecentMany(authors)
	}
	recents, oks := make([]posts.Recent, len(authors)), make([]bool, len(authors))
	for i, a := range authors {
		recents[i], oks[i] = s.deps.Posts.AuthorRecent(a)
	}
	return recents, oks
}

// maxRefillRounds bounds the refill reads of one request (each round is one parallel query round trip).
const maxRefillRounds = 3

// minRefillK is the smallest Limit of a refill query: a refilled chunk is one of the few that hold the newest posts.
const minRefillK = 5

// chunkState is one chunk's results so far: the newest-first prefix of its authors' posts inside the window.
type chunkState struct {
	authors []string
	posts   []*posts.Post
	// filled is true when the last query returned its full Limit, so more posts may exist below the last one.
	filled bool
	// need marks the chunk for the next read; k is that read's Limit.
	need bool
	k    int
}

// readChunks runs one query per chunk with need set, at most chunkConcurrency in flight and inside the instance's
// chunk-read budget. A chunk read before resumes strictly below its last post, so its posts stay one exact prefix.
func (s *Server) readChunks(ctx context.Context, cs []chunkState, w posts.Window) error {
	g, gctx := errgroup.WithContext(ctx)
	g.SetLimit(chunkConcurrency)
	for i := range cs {
		c := &cs[i]
		if !c.need {
			continue
		}
		c.need = false
		cw := w
		if len(c.posts) > 0 {
			last := PositionOf(c.posts[len(c.posts)-1])
			cw.Before = &last
		}
		g.Go(mw.RecoverGo(ctx, slog.Default(), chunkWorkerOp, func() error {
			if err := s.chunkReads.Acquire(gctx, 1); err != nil {
				return err
			}
			defer s.chunkReads.Release(1)
			ps, err := s.deps.Posts.ByAuthors(gctx, c.authors, cw, c.k)
			if err != nil {
				return logger.RedactErr(fmt.Errorf("timeline: chunk query: %w", err), c.authors...)
			}
			c.filled = len(ps) >= c.k
			c.posts = append(c.posts[:len(c.posts):len(c.posts)], ps...)
			return nil
		}))
	}
	return g.Wait()
}

// markRefills sets need on every filled chunk whose last post is newer than the cut: the limit-th newest post known
// so far (chunks and the author-recent pseudo source together), or every filled chunk when fewer than limit are known.
// Only such a chunk can hold an unseen post above the cut, so at most limit chunks are refilled. It returns how many.
func markRefills(cs []chunkState, extra []Source, limit int) int {
	// The cut is the limit-th position of all known posts, duplicates counted, newest first: read limit posts off the
	// runs of every source instead of sorting them all.
	var h runHeap
	for _, src := range extra {
		h = h.appendRuns(src.Posts, nil)
	}
	for i := range cs {
		h = h.appendRuns(cs[i].posts, nil)
	}
	h.init()
	var cut *posts.Position
	for k := 1; k <= limit; k++ {
		p := h.pop()
		if p == nil {
			break // fewer than limit known
		}
		if k == limit {
			pos := PositionOf(p)
			cut = &pos
		}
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

// storeChunk gives every author of a cold-open chunk that did not fill k an author-recent entry: the chunk
// returned everything, so an author with no posts gets an empty, non-truncated entry (free for 60 s).
func (s *Server) storeChunk(authors []string, ps []*posts.Post, loadedAt time.Time) {
	by := make(map[string][]*posts.Post, len(authors))
	for _, p := range ps {
		by[p.AuthorID] = append(by[p.AuthorID], p)
	}
	for _, a := range authors {
		mine := by[a]
		s.deps.Posts.StoreAuthorRecent(a, mine, len(mine) > posts.MaxRecent, loadedAt)
	}
}

// homeAuthors is the followees plus the caller, minus every author the caller blocks, mutes or is blocked by
// (even when a stale `following` still lists them), sorted for stable chunking.
func homeAuthors(uid string, snap graph.Snapshot) []string {
	out := make([]string, 0, len(snap.Following)+1)
	out = append(out, uid)
	for a := range snap.Following {
		if a != uid && allowedAuthor(snap, a) {
			out = append(out, a)
		}
	}
	sort.Strings(out[1:])
	return out
}

func allowedAuthor(snap graph.Snapshot, a string) bool {
	return !snap.Blocked[a] && !snap.Muted[a] && !snap.BlockedBy[a]
}

// covers reports whether a fresh entry answers the window without a query: it is complete
// (not truncated), or it holds an item at or below the window's lower bound, so everything above it is known.
func covers(rec posts.Recent, after *posts.Position) bool {
	if !rec.Truncated {
		return true
	}
	if after == nil || len(rec.Posts) == 0 {
		return false
	}
	return Compare(PositionOf(rec.Posts[len(rec.Posts)-1]), *after) >= 0
}

// inWindow keeps the entry's posts strictly below before and strictly above after.
func inWindow(ps []*posts.Post, before, after *posts.Position) []*posts.Post {
	// Entries are newest first. A full slice expression prevents a caller's
	// append from overwriting the rest of the shared cache entry.
	start, end := 0, len(ps)
	if before != nil {
		start = sort.Search(end, func(i int) bool { return Compare(PositionOf(ps[i]), *before) > 0 })
	}
	if after != nil {
		end = start + sort.Search(end-start, func(i int) bool { return Compare(PositionOf(ps[start+i]), *after) >= 0 })
	}
	return ps[start:end:end]
}

func chunk(xs []string, n int) [][]string {
	var out [][]string
	for len(xs) > 0 {
		m := min(n, len(xs))
		out = append(out, xs[:m:m])
		xs = xs[m:]
	}
	return out
}

// issued is the token set of one response plus the since_clamped log flag.
type issued struct {
	since, next, gap string
	clamped          bool
}

// tokens fills the three response tokens. Cold and refresh calls return a settle-watermark
// since_token; a refresh that could not reach its old since returns gap_page_token (Lower = the old since);
// scroll and gap pages return next_page_token (a gap page keeps its Lower) and no since_token.
func (s *Server) tokens(f feed, md mode, tok request, page Page, entries []time.Time, start time.Time) (it issued) {
	return s.tokensRev(f, md, tok, page, entries, start, -1)
}

// tokensRev is tokens for a feed whose since_token carries a revision (rev >= 0; negative = none).
func (s *Server) tokensRev(f feed, md mode, tok request, page Page, entries []time.Time, start time.Time, rev int64) (it issued) {
	switch md {
	case modeCold, modeRefresh:
		w := Watermark(start, entries, s.settle)
		np, clamped := NextSince(tok.Since, page.Newest, w)
		it.clamped = clamped
		if rev >= 0 {
			it.since = s.codec.encodeSinceRev(f, np, rev)
		} else {
			it.since = s.codec.encodeSince(f, np)
		}
		if page.HasMore {
			if md == modeRefresh {
				it.gap = s.codec.encodePage(f, page.Last, tok.Since)
			} else {
				it.next = s.codec.encodePage(f, page.Last, nil)
			}
		}
	default:
		if page.HasMore {
			it.next = s.codec.encodePage(f, page.Last, tok.Lower)
		}
	}
	return it
}

// toViews renders a page with the viewer's state (following: the viewer's followed authors, for the wire-visibility hint; blocked: the viewer's blocked authors, set only by GetUserTimeline for viewer_poll_vote_blocked, nil elsewhere because lists drop such rows): one cached userLikes read per request when FEATURE_ENGAGEMENT or
// FEATURE_BOOKMARKS is on for uid (0 when the page is empty; posts.HydrateViewer), else every flag false. Without
// engagement only the bookmarks are hydrated, so no like or repost flag leaks.
// applyFeedReason sets PostView.FeedReason when FEATURE_FEED_EXPLAINER is on for uid (0 extra reads).
// Precedence: FOLLOWED > LIST > COMMUNITY > TRENDING. Self-authored rows on Home stay UNSPECIFIED.
func (s *Server) applyFeedReason(uid string, views []*postsv1.PostView, ps []*posts.Post, following map[string]bool, base postsv1.FeedReason) {
	if s.deps.Flags == nil || !s.deps.Flags.Enabled(uid, FeedExplainerFlagName) {
		return
	}
	for i, v := range views {
		if i >= len(ps) || v == nil {
			continue
		}
		p := ps[i]
		if base == postsv1.FeedReason_FEED_REASON_FOLLOWED && p.AuthorID == uid {
			continue
		}
		if p.AuthorID != uid && following[p.AuthorID] {
			v.FeedReason = postsv1.FeedReason_FEED_REASON_FOLLOWED
			continue
		}
		v.FeedReason = base
	}
}

func (s *Server) toViews(ctx context.Context, uid string, following, blocked map[string]bool, ps []*posts.Post, embed map[string]postsv1.EmbedViewerState) []*postsv1.PostView {
	var vs posts.ViewerSet
	if len(ps) > 0 {
		vs = posts.HydrateViewer(ctx, s.deps.Flags, s.deps.Viewer, uid)
	}
	vs = posts.HydrateStories(ctx, s.deps.Flags, s.stories, posts.HydrateBeacons(ctx, s.deps.Flags, s.plans, vs, uid, ps...), ps...).WithBlockedAuthors(blocked)
	out := make([]*postsv1.PostView, 0, len(ps))
	for _, p := range ps {
		v := posts.ToView(p, vs, uid)
		if st, ok := embed[p.ID]; ok {
			posts.ApplyEmbedState(v, st) // the only place the PROTECTED strip happens
		}
		protected, known := s.aud.ProtectedStatus(ctx, uid, p.AuthorID, following[p.AuthorID])
		posts.ApplyWireVisibility(v, protected)        // FOLLOWERS while the author is protected (D2)
		posts.ApplyPublicViews(v, p, protected, known) // view_count once over the threshold, never for a protected or unknown author (F1)
		out = append(out, v)
	}
	return out
}

// filterEmbeds applies embedAllowed and the audience rules to a profile page: a REPOST of a
// protected author's post the caller may not see is dropped, a QUOTE of one is kept with a PROTECTED embed state. The
// caller's graph snapshot is the one checkVisible just read (cached), so the filter reads nothing more. A page with no
// REPOST or QUOTE, and no private community's post by someone else, skips it. A caller viewing their own profile skips embedAllowed (their own copies are kept, D13) but
// not the audience rule: a copy of a post whose author protected since stays hidden from its copier. That case reads
// the caller's graph (cached 60 s) only when the page holds a copy of someone else's post.
func (s *Server) filterEmbeds(ctx context.Context, caller, target string, ps []*posts.Post) ([]*posts.Post, map[string]postsv1.EmbedViewerState, error) {
	need := false
	for _, p := range ps {
		if (p.Kind == posts.KindRepost || p.Kind == posts.KindQuote) && (caller != target || (s.aud.Enabled() && p.EmbeddedAuthor() != "" && p.EmbeddedAuthor() != caller)) {
			need = true
			break
		}
		if (p.PrivateCommunityID != "" || p.HeldByCommunity()) && p.AuthorID != caller { // members only, or author only (Decide)
			need = true
			break
		}
	}
	if !need {
		return ps, nil, nil
	}
	snap, err := s.deps.Graph.Snapshot(ctx, caller)
	if err != nil {
		return nil, nil, logger.RedactErr(fmt.Errorf("timeline: caller graph: %w", err), caller)
	}
	af := s.newAudienceFilter(ctx, caller, snap)
	if caller == target {
		af.surface = posts.SurfaceOwnProfile // the owner's own REPOSTs of a protected post stay as undoable PROTECTED rows (W3-36 L-2)
	}
	out := make([]*posts.Post, 0, len(ps))
	for _, p := range ps {
		if caller != target && !embedAllowed(snap, caller, p) {
			continue
		}
		if af.keep(p) {
			out = append(out, p)
		}
	}
	if err := af.finish(); err != nil {
		return nil, nil, err
	}
	return out, af.embed, nil
}

// embedAllowed is the feed filter: a REPOST or QUOTE is dropped when the author of the post it
// copies is blocked or muted by the viewer, or blocks the viewer, so no content of such a user leaks through a
// copy. The viewer's own copies and tombstones (no embedded author) are kept. When the viewer's blockedBy set
// overflowed it cannot prove an embedded author does not block them, so a foreign copy fails closed (the same
// choice posts makes for GetThread context; no extra graph read per row).
func embedAllowed(snap graph.Snapshot, uid string, p *posts.Post) bool {
	a := p.EmbeddedAuthor()
	if a == "" || a == uid || p.AuthorID == uid {
		return true
	}
	if snap.BlockedByOverflow {
		return false
	}
	return allowedAuthor(snap, a)
}

// user implements GetUserTimeline (D13-D16). It reads the target users doc, the caller graph (and the target
// graph when the caller's blockedBy overflowed) and one query of Limit(page_size); a Posts-tab first page
// or an empty refresh served by a fresh author-recent entry needs no query. The Media and Reposts tabs always run that one query
// (no author-recent entry) and need FEATURE_PROFILE_TABS: they are refused before any read when it is off.
func (s *Server) user(ctx context.Context, caller string, req *timelinev1.GetUserTimelineRequest) (*timelinev1.GetUserTimelineResponse, error) {
	start := s.now()
	tab, err := s.resolveTab(ctx, caller, req)
	if err != nil {
		return nil, err
	}
	target := req.GetUserId()
	if target == "" || !identity.ValidUserID(target) {
		return nil, apierr.Validation("user_id", ids.UIDMessage)
	}
	limit := limits.ClampPageSize(req.GetPageSize())
	f := userFeed(caller, target, tab)
	tok, err := s.codec.parse(f, req.GetSinceToken(), req.GetPageToken())
	if err != nil {
		return nil, err
	}
	md := tok.mode()
	logger.SetRequestField(ctx, fieldOp, opUser)
	logger.SetRequestField(ctx, fieldMode, string(md))
	logger.SetRequestField(ctx, fieldPageSize, limit)

	protected, following, blocked, err := s.checkVisible(ctx, caller, target)
	if err != nil {
		return nil, err
	}
	if protected {
		// Decided before the author-recent cache or any page is read, whatever the tab or token. No posts,
		// no tokens, no removed_ids: the client shows the protected view and replaces its cached feed for this author.
		logger.SetRequestField(ctx, fieldAuthorProtected, true)
		return &timelinev1.GetUserTimelineResponse{AuthorProtected: true}, nil
	}
	if tok.Reached {
		return &timelinev1.GetUserTimelineResponse{}, nil
	}

	removed, err := s.removedIDs(ctx, tok, []string{target})
	if err != nil {
		return nil, err
	}

	res, err := s.userPage(ctx, target, tab, tok, limit, start)
	if err != nil {
		return nil, err
	}
	// The embed filter is a privacy rule, not a viewer feature: it applies whatever the caller's
	// FEATURE_ENGAGEMENT state is (the flags only gate viewer-flag hydration).
	items, embed, err := s.filterEmbeds(ctx, caller, target, res.page.Items)
	if err != nil {
		return nil, err
	}
	// Author status (F-03) of the posts the page's copies embed: the target itself was proven ACTIVE by checkVisible, so a
	// page without a copy of another author's post asks the Directory nothing.
	if items, err = s.activeOnly(ctx, caller, items, embed, target); err != nil {
		return nil, err
	}
	out := &timelinev1.GetUserTimelineResponse{Posts: s.toViews(ctx, caller, following, blocked, items, embed), RemovedIds: removed}
	it := s.tokens(f, md, tok, res.page, res.entries, start)
	out.SinceToken, out.NextPageToken, out.GapPageToken = it.since, it.next, it.gap
	logger.SetRequestField(ctx, fieldClamped, it.clamped)
	logger.SetRequestField(ctx, fieldCacheHit, res.cacheHit)
	logger.SetRequestField(ctx, fieldReturned, len(items))
	logger.SetRequestField(ctx, fieldFiltered, len(res.page.Items)-len(items))
	logger.SetRequestField(ctx, fieldGap, out.GetGapPageToken() != "")
	return out, nil
}

// resolveTab turns the request's tab and include_replies into the effective tab, logs it, and applies the
// tab's flag. It runs before any Firestore access and reads nothing:
//   - a tab number this build does not know is VALIDATION field=tab (the tab is part of the token binding, so a guess
//     could hand a client a feed that its tokens then reject);
//   - MEDIA and REPOSTS need profile_tabs on for the caller: FAILED_PRECONDITION + FEATURE_DISABLED with metadata
//     feature=profile_tabs (flags.Guard also logs feature_disabled and outcome=rejected:feature_disabled). POSTS,
//     REPLIES and UNSPECIFIED are ungated.
func (s *Server) resolveTab(ctx context.Context, caller string, req *timelinev1.GetUserTimelineRequest) (userTab, error) {
	tab, ok := effectiveTab(req.GetTab(), req.GetIncludeReplies())
	if !ok {
		logger.SetRequestField(ctx, fieldTab, tabUnknownLog)
		return "", apierr.Validation("tab", "tab is not supported")
	}
	logger.SetRequestField(ctx, fieldTab, string(tab))
	if !tab.gated() {
		return tab, nil
	}
	var enabled func(uid, name string) bool
	if s.deps.Flags != nil {
		enabled = s.deps.Flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, caller, ProfileTabsFlagName); err != nil {
		logger.SetRequestField(ctx, "feature", ProfileTabsFlagName)
		return "", flags.DisabledError().WithMeta("feature", ProfileTabsFlagName)
	}
	return tab, nil
}

// checkVisible answers NOT_FOUND, byte-identical to GetProfile's missing-user error, for a missing,
// non-ACTIVE or caller-blocking target (D6). A caller who blocks or mutes the target still sees the posts.
// After those rules it applies: protected is true when the target is a protected account and the caller is
// neither that account nor a follower of it, so every tab answers author_protected. The decision uses the caller's
// graph snapshot checkVisible already read (it also returns the caller's following set for the wire-visibility hint, L-4) and the detached
// protected-set loader, and runs before any page or author-recent entry is touched. A set error is UNAVAILABLE.
// Staleness bound: a follow, unfollow or toggle is seen within CACHE_TTL (60 s, the graph and set caches).
func (s *Server) checkVisible(ctx context.Context, caller, target string) (protected bool, following, blocked map[string]bool, err error) {
	profs, err := s.deps.Directory.GetProfiles(ctx, []string{target})
	if err != nil {
		return false, nil, nil, logger.RedactErr(fmt.Errorf("timeline: target profile: %w", err), caller, target)
	}
	if _, ok := profs[target]; !ok {
		return false, nil, nil, identity.ProfileNotFoundError()
	}
	if target == caller {
		return false, nil, nil, nil
	}
	snap, err := s.deps.Graph.Snapshot(ctx, caller)
	if err != nil {
		return false, nil, nil, logger.RedactErr(fmt.Errorf("timeline: caller graph: %w", err), caller, target)
	}
	if snap.BlockedBy[target] {
		return false, nil, nil, identity.ProfileNotFoundError()
	}
	if snap.BlockedByOverflow {
		ts, err := s.deps.Graph.Snapshot(ctx, target)
		if err != nil {
			return false, nil, nil, logger.RedactErr(fmt.Errorf("timeline: target graph: %w", err), caller, target)
		}
		if ts.Blocked[caller] {
			return false, nil, nil, identity.ProfileNotFoundError()
		}
	}
	ok, err := s.aud.VisibleAuthor(ctx, caller, target, snap)
	if err != nil {
		return false, nil, nil, err
	}
	return !ok, snap.Following, snap.Blocked, nil
}

type userResult struct {
	page     Page
	entries  []time.Time
	cacheHit bool
}

// userPage returns one page of target's posts: from the author-recent entry when it answers the window (Posts
// tab only), else one Limit(page_size) query (never page_size+1, D16: a full page always gets a next token). The
// Replies, Media and Reposts tabs always query; Media and Reposts have no instance cache.
func (s *Server) userPage(ctx context.Context, target string, tab userTab, tok request, limit int, start time.Time) (userResult, error) {
	var res userResult
	if tab == tabPosts {
		switch md := tok.mode(); {
		case md == modeCold && limit <= userFirstPageMax:
			rec, ok := s.deps.Posts.AuthorRecent(target)
			if ok && (!rec.Truncated || len(rec.Posts) >= limit) {
				res.cacheHit = true
				res.entries = []time.Time{rec.LoadedAt}
				res.page = Merge([]Source{{Posts: rec.Posts, Filled: rec.Truncated}}, limit, moderationVisible)
				return res, nil
			}
			// Miss: fill the entry with a Limit(20) query and serve the first page from it.
			ps, err := s.deps.Posts.ByAuthor(ctx, target, false, posts.Window{}, userFirstPageMax)
			if err != nil {
				return res, logger.RedactErr(fmt.Errorf("timeline: user posts: %w", err), target)
			}
			truncated := len(ps) >= userFirstPageMax
			s.deps.Posts.StoreAuthorRecent(target, ps, truncated, start)
			res.page = Merge([]Source{{Posts: ps, Filled: truncated}}, limit, moderationVisible)
			return res, nil
		case md == modeRefresh:
			if rec, ok := s.deps.Posts.AuthorRecent(target); ok && covers(rec, tok.Since) {
				res.cacheHit = true
				res.entries = []time.Time{rec.LoadedAt}
				res.page = Merge([]Source{{Posts: inWindow(rec.Posts, nil, tok.Since)}}, limit, moderationVisible)
				return res, nil
			}
		}
	}
	ps, err := s.tabQuery(ctx, target, tab, tok.window(), limit)
	if err != nil {
		return res, logger.RedactErr(fmt.Errorf("timeline: user %s: %w", tab, err), target)
	}
	res.page = Merge([]Source{{Posts: ps, Filled: len(ps) >= limit}}, limit, moderationVisible)
	return res, nil
}

// tabQuery is the one Limit(limit) query of a tab inside the window: the Posts tab's root posts, the Replies tab's
// all posts, the Media tab's hasMedia posts (ByAuthorMedia) or the Reposts tab's REPOST items (ByAuthorKind). Each
// reads one row per post returned (1 when empty). None filters visibility, blocks or mutes: the timeline does.
func (s *Server) tabQuery(ctx context.Context, target string, tab userTab, w posts.Window, limit int) ([]*posts.Post, error) {
	switch tab {
	case tabArticles:
		reader, ok := s.deps.Posts.(posts.ArticleReader)
		if !ok {
			return nil, fmt.Errorf("timeline: article reader unavailable")
		}
		return reader.ByAuthorArticles(ctx, target, w, limit)
	case tabMedia:
		return s.deps.Posts.ByAuthorMedia(ctx, target, w, limit)
	case tabReposts:
		return s.deps.Posts.ByAuthorKind(ctx, target, posts.KindRepost, w, limit)
	default:
		return s.deps.Posts.ByAuthor(ctx, target, tab == tabReplies, w, limit)
	}
}

// moderationVisible keeps the posts a moderator has not hidden (takedown and suspension are a moderation field on the doc, so this filter costs no read).
// It deliberately does not read the stored `visibility` (always PUBLIC):
// who may see an author is decided per viewer by posts.Audience (audienceFilter, checkVisible), never by the doc.
func moderationVisible(p *posts.Post) bool { return p.Visible() }
