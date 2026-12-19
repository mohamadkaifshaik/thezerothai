package search

import (
	"context"
	"fmt"
	"log/slog"
	"math"
	"slices"
	"sync"
	"time"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	searchv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/search/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

const (
	// exploreFeedDefaultPage is page_size 0 (the grid's page, a multiple of its 3 columns); exploreFeedMaxPage the clamp.
	exploreFeedDefaultPage = 24
	exploreFeedMaxPage     = 50
	// candidateWindowSize is how many of the newest media-feed rows the shared candidate window scans, read in pages of
	// candidateWindowPage (ByMediaFeed clamps its limit to 50).
	candidateWindowSize = 200
	candidateWindowPage = 50
	// candidateWindowTTL is the staleness bound of the window on an instance.
	candidateWindowTTL = 60 * time.Second
	// windowFlightKey is the singleflight key of the window load (a tag never contains '|', so it never meets an entry load).
	windowFlightKey = "explore|window"
	// signalLikes and signalBookmarks are how many recent likes and bookmarks feed the affinity.
	signalLikes     = 50
	signalBookmarks = 50
	// affinityAuthors is how many top affinity authors the recommended source reads newest media of.
	affinityAuthors = 5
	// authorsPage is one ByAuthors read (the reader clamps to 50).
	authorsPage = 50
	// followingRounds bounds the following source's reads per call (the stall guard: a run of text-only posts or reposts
	// by followees moves the position by at most followingRounds*authorsPage rows a call, never stalling it).
	followingRounds = 3
	// followingMaxRounds is the hard read bound of the following source per call (10 reads, 500 rows). When the merged
	// page is empty while following's last read was full, the call keeps reading following (and filtering) from the
	// advanced position until one item survives or a read is short. If this bound is reached with nothing to serve, the
	// feed ENDS: an empty page with token "" (never an empty page with a token).
	followingMaxRounds = 10
)

// windowCache is the instance copy of the candidate window. rows is shared and never mutated.
type windowCache struct {
	mu   sync.Mutex
	rows []*posts.Post
	at   time.Time
	set  bool
}

func (c *windowCache) get(now time.Time) ([]*posts.Post, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if !c.set || !now.Before(c.at.Add(candidateWindowTTL)) || now.Before(c.at) {
		return nil, false
	}
	return c.rows, true
}

func (c *windowCache) put(rows []*posts.Post, now time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.rows, c.at, c.set = rows, now, true
}

// candidateWindow scans up to the candidateWindowSize newest media-feed rows (ByMediaFeed, paged with Window.Before because
// the reader clamps to 50) and keeps the ones that pass keepMediaFeed (the media ones), newest first, unfiltered per viewer. It is shared across callers and
// cached candidateWindowTTL per instance; concurrent misses share one load (singleflight), detached from the first
// caller's cancellation. The returned slice is shared: never mutate it.
//
// Future: move to a precomputed sweep (see trends sweep) for a longer window and lower per-call cost.
func (r *postsRuntime) candidateWindow(ctx context.Context) ([]*posts.Post, error) {
	if rows, ok := r.window.get(r.d.Now()); ok {
		return rows, nil
	}
	v, err, _ := r.sf.Do(windowFlightKey, func() (any, error) {
		if rows, ok := r.window.get(r.d.Now()); ok { // the previous leader filled it between our get and Do
			return rows, nil
		}
		lctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), entryLoadTimeout)
		defer cancel()
		rows, err := r.loadWindow(lctx)
		if err != nil {
			return nil, err
		}
		r.window.put(rows, r.d.Now())
		return rows, nil
	})
	if err != nil {
		return nil, fmt.Errorf("search: explore window: %w", err)
	}
	return v.([]*posts.Post), nil
}

func (r *postsRuntime) loadWindow(ctx context.Context) ([]*posts.Post, error) {
	out := make([]*posts.Post, 0, candidateWindowSize)
	var w posts.Window
	for scanned := 0; scanned < candidateWindowSize; {
		n := min(candidateWindowPage, candidateWindowSize-scanned)
		rows, err := r.d.Posts.ByMediaFeed(ctx, w, n)
		if err != nil {
			return nil, err
		}
		scanned += len(rows)
		for _, p := range rows {
			if keepMediaFeed(p) {
				out = append(out, p)
			}
		}
		if len(rows) < n {
			break
		}
		last := rows[len(rows)-1]
		w.Before = &posts.Position{CreatedAt: last.CreatedAt, ID: last.ID}
	}
	return out, nil
}

// finite maps NaN and Inf to 0, so every sealed position marshals (a failed seal would silently end the feed).
func finite(x float64) float64 {
	if math.IsNaN(x) || math.IsInf(x, 0) {
		return 0
	}
	return x
}

// rankCmp is the ranked order of viral and recommended: score desc, then id asc. The cursor stores exactly this key, so
// "after the position" and the sort agree. ViewCount is not part of it: a count the viewer may not see must never
// order the feed.
func rankCmp(a, b exploreCand) int {
	if a.Score != b.Score {
		if a.Score > b.Score {
			return -1
		}
		return 1
	}
	switch {
	case a.Post.ID < b.Post.ID:
		return -1
	case a.Post.ID > b.Post.ID:
		return 1
	}
	return 0
}

// rankedAfter reports whether (score, id) comes strictly after pos in rankCmp order (a nil pos: the source has not started).
func rankedAfter(score float64, id string, pos *sourcePos) bool {
	if pos == nil {
		return true
	}
	if score != pos.Score {
		return score < pos.Score
	}
	return id > pos.ID
}

// exploreFeedPage runs one ExploreFeed page. Order: page size, token (both before any read), hidden set, graph snapshot,
// signals, window, the three sources, one per-viewer filter over their union, merge, cut, render, seal.
//
// Sources (own posts, hidden posts, replies and REPOSTs are never candidates; keepMediaFeed is the row rule):
//   - following: ByAuthors over snap.RecentFollowing (newest <= 30 followees), newest first from the token's (createdAt,
//     id), up to followingRounds reads until a page's worth of candidates (up to followingMaxRounds when the page would be empty). Posts by those authors belong to following only
//     (viral and recommended skip them), so following never overlaps the others.
//   - viral: the window ranked by viralScore at the session's snapshot time, ties by id.
//   - recommended: window posts plus ByAuthors(top affinityAuthors) whose affinity score is > 0, ranked by that score,
//     ties by id, excluding posts the caller liked or bookmarked. No signals: no recommended items.
//
// Dedupe is page-local with priority viral > recommended (mergeExplore over prefixes that fit the page, see mergePage);
// across pages a post already passed by viral's position is no recommended candidate and the reverse, so a post is
// served once while the counts and the caller's signals do not change. A cache refresh between pages can repeat a post
// (spec, My call 8).
//
// The token holds each source's last consumed position, the snapshot time (decay is evaluated at one instant per
// session) and the interleave phase (small pages continue the recommended, viral, following cycle); it is "" when no source has anything left. A failing source (window, ByAuthors, signals) is
// logged and counts as empty: every source failing is an empty page with no token, not an error. The hidden set is a
// drop rule, not a source: failing to read it is an error.
func (r *postsRuntime) exploreFeedPage(ctx context.Context, uid string, pageSize int32, token string) (*searchv1.ExploreFeedResponse, error) {
	if pageSize < 0 {
		return nil, apierr.Validation("page_size", "page_size must not be negative")
	}
	n := int(pageSize)
	switch {
	case n == 0:
		n = exploreFeedDefaultPage
	case n > exploreFeedMaxPage:
		n = exploreFeedMaxPage
	}
	issued := r.d.Now()
	cur := exploreFeedCursor{SnapshotAt: issued}
	if token != "" {
		c, err := openExploreCursor(r.d.CursorKey, uid, token, issued)
		if err != nil {
			return nil, err
		}
		cur = c
	}
	at := cur.SnapshotAt

	hidden, err := r.hiddenSet(ctx, uid) // a drop rule: unreadable is an error, never an unchecked page
	if err != nil {
		return nil, err
	}
	hiddenIDs := make(map[string]bool, len(hidden))
	for _, h := range hidden {
		hiddenIDs[h.PostID] = true
	}
	snap, err := r.d.Graph.Snapshot(ctx, uid)
	if err != nil {
		return nil, logger.RedactErr(fmt.Errorf("search: caller graph: %w", err), uid)
	}
	var followees []string
	owned := map[string]bool{}
	for _, a := range snap.RecentFollowing {
		if a != uid && !owned[a] && len(followees) < posts.MaxByAuthors {
			followees = append(followees, a)
			owned[a] = true
		}
	}
	eligible := func(p *posts.Post) bool {
		return p != nil && p.AuthorID != uid && !hiddenIDs[p.ID] && keepMediaFeed(p)
	}

	var liked, bookmarked []*posts.Post
	if r.signals != nil {
		if liked, bookmarked, err = r.signals.Recent(ctx, uid, signalLikes, signalBookmarks); err != nil {
			warnSource(ctx, "signals", logger.RedactErr(err, uid))
			liked, bookmarked = nil, nil
		}
	}
	aff := buildAffinity(liked, bookmarked, hidden)
	engaged := map[string]bool{}
	for _, p := range append(slices.Clone(liked), bookmarked...) {
		if p != nil {
			engaged[p.ID] = true
		}
	}

	window, err := r.candidateWindow(ctx)
	if err != nil {
		warnSource(ctx, "window", logger.RedactErr(err, uid))
		window = nil
	}

	// viral: every eligible window post not owned by following, ranked.
	viralAll := make([]exploreCand, 0, len(window))
	viralKey := map[string]float64{}
	for _, p := range window {
		if eligible(p) && !owned[p.AuthorID] {
			s := finite(viralScore(p, at))
			viralAll = append(viralAll, exploreCand{Post: p, Source: searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL, Score: s})
			viralKey[p.ID] = s
		}
	}
	slices.SortStableFunc(viralAll, rankCmp)

	// recommended: window posts and the top affinity authors' newest media with a positive affinity score.
	recAll := []exploreCand{}
	recKey := map[string]float64{}
	if !aff.empty() {
		pool := slices.Clone(window)
		var authors []string
		for _, a := range aff.topAuthors(-1) {
			if a != uid && !owned[a] {
				authors = append(authors, a)
				if len(authors) == affinityAuthors {
					break
				}
			}
		}
		if len(authors) > 0 {
			extra, err := r.d.Posts.ByAuthors(ctx, authors, posts.Window{}, authorsPage)
			if err != nil {
				warnSource(ctx, "recommended authors", logger.RedactErr(err, append([]string{uid}, authors...)...))
			}
			pool = append(pool, extra...)
		}
		for _, p := range pool {
			if !eligible(p) || owned[p.AuthorID] || engaged[p.ID] {
				continue
			}
			if _, dup := recKey[p.ID]; dup {
				continue
			}
			if s := finite(aff.score(p, at)); s > 0 {
				recAll = append(recAll, exploreCand{Post: p, Source: searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED, Score: s})
				recKey[p.ID] = s
			}
		}
		slices.SortStableFunc(recAll, rankCmp)
	}

	// Remaining: after the source's own position, minus what the other source already passed.
	passed := func(keys map[string]float64, pos *sourcePos, id string) bool {
		s, ok := keys[id]
		return ok && !rankedAfter(s, id, pos)
	}
	var viralRem, recRem []exploreCand
	for _, c := range viralAll {
		if rankedAfter(c.Score, c.Post.ID, cur.Viral) && !passed(recKey, cur.Recommended, c.Post.ID) {
			viralRem = append(viralRem, c)
		}
	}
	for _, c := range recAll {
		if rankedAfter(c.Score, c.Post.ID, cur.Recommended) && !passed(viralKey, cur.Viral, c.Post.ID) {
			recRem = append(recRem, c)
		}
	}

	folRows, folFull, folReads := r.followingRows(ctx, uid, followees, cur.Following, n, eligible, followingRounds)
	var folRem []exploreCand
	for _, p := range folRows {
		if eligible(p) {
			folRem = append(folRem, exploreCand{Post: p, Source: searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING})
		}
	}

	// One per-viewer filter over the union (moderation, blocks and mutes either way, author status, protected authors).
	union := make([]*posts.Post, 0, len(viralRem)+len(recRem)+len(folRem))
	inUnion := map[string]bool{}
	for _, list := range [][]exploreCand{folRem, viralRem, recRem} {
		for _, c := range list {
			if !inUnion[c.Post.ID] {
				inUnion[c.Post.ID] = true
				union = append(union, c.Post)
			}
		}
	}
	fl, err := r.filterSnap(ctx, uid, union, false, snap)
	if err != nil {
		return nil, err
	}
	kept := make(map[string]bool, len(fl.kept))
	for _, p := range fl.kept {
		kept[p.ID] = true
	}
	keep := func(in []exploreCand) []exploreCand {
		out := in[:0:0]
		for _, c := range in {
			if kept[c.Post.ID] {
				out = append(out, c)
			}
		}
		return out
	}
	folRem, viralRem, recRem = keep(folRem), keep(viralRem), keep(recRem)
	viralRem, recRem = r.dropMisleading(ctx, viralRem, recRem)

	page, phase := mergePage(folRem, viralRem, recRem, n, cur.Phase)

	// Never an empty page with a token: viral and recommended are empty here, so only following may have more. Keep
	// reading it from after the last row read, up to followingMaxRounds reads per call; at the bound the feed ends.
	for len(page) == 0 && folFull {
		if folReads >= followingMaxRounds {
			folFull = false // hard bound reached with nothing visible: the feed ends ("" token)
			break
		}
		last := folRows[len(folRows)-1]
		var used int
		folRows, folFull, used = r.followingRows(ctx, uid, followees, &sourcePos{At: last.CreatedAt, ID: last.ID}, n, eligible,
			min(followingRounds, followingMaxRounds-folReads))
		folReads += used
		folRem = folRem[:0]
		var more []*posts.Post
		for _, p := range folRows {
			if eligible(p) {
				folRem = append(folRem, exploreCand{Post: p, Source: searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING})
				more = append(more, p)
			}
		}
		ffl, err := r.filterSnap(ctx, uid, more, false, snap)
		if err != nil {
			return nil, err
		}
		ffl.tally.add(fl.tally)
		fl = ffl
		kept = make(map[string]bool, len(fl.kept))
		for _, p := range fl.kept {
			kept[p.ID] = true
		}
		folRem = keep(folRem)
		page, phase = mergePage(folRem, nil, nil, n, cur.Phase)
	}

	next := exploreFeedCursor{SnapshotAt: at, Following: cur.Following, Viral: cur.Viral, Recommended: cur.Recommended, Phase: phase}
	served := make(map[string]bool, len(page))
	servedFol := 0
	var lastFol *posts.Post
	for _, c := range page { // each source's items come in its ranked order, so the last one wins
		served[c.Post.ID] = true
		switch c.Source {
		case searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL:
			next.Viral = &sourcePos{Score: c.Score, ID: c.Post.ID}
		case searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_RECOMMENDED:
			next.Recommended = &sourcePos{Score: c.Score, ID: c.Post.ID}
		case searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING:
			servedFol++
			lastFol = c.Post
		}
	}
	// When following served nothing this page while it still has unserved candidates (the other sources took every
	// slot), its position stays where it was and the next page reads the same rows again: up to followingRounds
	// ByAuthors reads repeated per page. That is deliberate: advancing past rows read but not served would skip eligible
	// posts, and the repeat is bounded (followingRounds reads) and ends as soon as following gets a slot.
	switch {
	case servedFol == len(folRem) && len(folRows) > 0: // everything read was consumed: resume after the last row READ
		last := folRows[len(folRows)-1]
		next.Following = &sourcePos{At: last.CreatedAt, ID: last.ID}
	case lastFol != nil:
		next.Following = &sourcePos{At: lastFol.CreatedAt, ID: lastFol.ID}
	}
	unserved := func(list []exploreCand, pos *sourcePos) bool {
		for _, c := range list {
			if !served[c.Post.ID] && rankedAfter(c.Score, c.Post.ID, pos) {
				return true
			}
		}
		return false
	}
	more := servedFol < len(folRem) || folFull || unserved(viralRem, next.Viral) || unserved(recRem, next.Recommended)

	ps := make([]*posts.Post, len(page))
	for i, c := range page {
		ps[i] = c.Post
	}
	views := r.views(ctx, uid, ps, fl)
	explainerOn := r.fc != nil && r.fc.Enabled(uid, posts.FeedExplainerFlagName)
	resp := &searchv1.ExploreFeedResponse{Items: make([]*searchv1.ExploreFeedItem, len(page))}
	for i, c := range page {
		if explainerOn && views[i] != nil {
			// Precedence: FOLLOWED > LIST > COMMUNITY > TRENDING.
			switch {
			case c.Source == searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_FOLLOWING || snap.Following[c.Post.AuthorID]:
				views[i].FeedReason = postsv1.FeedReason_FEED_REASON_FOLLOWED
			case c.Post.Community != nil && !c.Post.CommunityHidden:
				views[i].FeedReason = postsv1.FeedReason_FEED_REASON_COMMUNITY
			default:
				views[i].FeedReason = postsv1.FeedReason_FEED_REASON_TRENDING
			}
		}
		resp.Items[i] = &searchv1.ExploreFeedItem{Post: views[i], Source: c.Source}
	}
	if more {
		resp.NextPageToken = sealExploreCursor(r.d.CursorKey, uid, next, issued)
	}
	logTally(ctx, len(resp.Items), fl.tally)
	return resp, nil
}

// followingRows reads the followees' posts newest first, strictly older than pos, up to rounds reads of authorsPage,
// stopping once n candidates (eligible rows, before the per-viewer filter) were read or a read was not full. full reports
// whether the last read was full (older rows may exist); reads is how many reads ran. A failed read is logged and ends
// the reads (full false).
func (r *postsRuntime) followingRows(ctx context.Context, uid string, followees []string, pos *sourcePos, n int, eligible func(*posts.Post) bool, rounds int) (rows []*posts.Post, full bool, reads int) {
	if len(followees) == 0 {
		return nil, false, 0
	}
	var w posts.Window
	if pos != nil {
		w.Before = &posts.Position{CreatedAt: pos.At, ID: pos.ID}
	}
	cands := 0
	for range rounds {
		got, err := r.d.Posts.ByAuthors(ctx, followees, w, authorsPage)
		reads++
		if err != nil {
			warnSource(ctx, "following", logger.RedactErr(err, append([]string{uid}, followees...)...))
			return rows, false, reads
		}
		rows = append(rows, got...)
		full = len(got) == authorsPage
		for _, p := range got {
			if eligible(p) {
				cands++
			}
		}
		if !full || cands >= n {
			break
		}
		last := got[len(got)-1]
		w.Before = &posts.Position{CreatedAt: last.CreatedAt, ID: last.ID}
	}
	return rows, full, reads
}

// mergePage is mergeExplorePhase over prefixes that fit the page, starting the cycle at phase; it returns the page and
// the next page's phase. Viral (priority over recommended) gets only as many candidates as it serves on this page,
// found by shrinking its prefix until it serves all of it, so a post deduped out of recommended is always served by
// viral on this page; recommended may serve a post viral will not reach this page (the cross-exclusion then keeps it
// out of viral later). Following never overlaps either.
func mergePage(fol, viral, rec []exploreCand, n, phase int) ([]exploreCand, int) {
	kv := min(len(viral), n)
	for {
		out, next := mergeExplorePhase(fol[:min(len(fol), n)], viral[:kv], rec[:min(len(rec), n+kv)], n, phase)
		sv := 0
		for _, c := range out {
			if c.Source == searchv1.ExploreFeedSource_EXPLORE_FEED_SOURCE_VIRAL {
				sv++
			}
		}
		if sv >= kv {
			return out, next
		}
		kv = sv
	}
}

// warnSource logs a source that failed and is treated as empty (counts and the cause only; err is already redacted).
func warnSource(ctx context.Context, source string, err error) {
	logger.L(ctx, slog.Default()).WarnContext(ctx, "search: explore feed source unavailable", "source", source, "err", err)
}

// dropMisleading leaves posts of a Full Story an operator marked misleading (a scam warning always is), and reposts and
// quotes of them, out of Explore's two non-follower sources; the Following source keeps them (followers still see them). One batch read of the stories
// of both lists, none when no post has a story. A failed read leaves out every post that carries a story (logged
// without ids): ranking never fails on it, and an unchecked story never reaches non-followers.
func (r *postsRuntime) dropMisleading(ctx context.Context, viral, rec []exploreCand) ([]exploreCand, []exploreCand) {
	ps := make([]*posts.Post, 0, len(viral)+len(rec))
	for _, list := range [][]exploreCand{viral, rec} {
		for _, c := range list {
			ps = append(ps, c.Post)
		}
	}
	bad, err := posts.MisleadingStories(ctx, r.d.Stories, ps...)
	failed := err != nil
	if failed {
		// Fail closed (Full Story audit P1-7): without the check, no post carrying a story is promoted to
		// non-followers this time (a scam or misleading story would otherwise reach Viral and Recommended).
		logger.SetRequestField(ctx, "explore_misleading_check_failed", true)
	} else if len(bad) == 0 {
		return viral, rec
	}
	held := func(storyID string) bool { return storyID != "" && (failed || bad[storyID]) }
	drop := func(in []exploreCand) []exploreCand {
		out := in[:0:0]
		for _, c := range in {
			if !held(c.Post.StoryID) && (c.Post.Embedded == nil || !held(c.Post.Embedded.StoryID)) {
				out = append(out, c)
			}
		}
		return out
	}
	return drop(viral), drop(rec)
}
