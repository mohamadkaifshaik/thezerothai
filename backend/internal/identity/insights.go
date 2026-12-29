// insights.go is GetCreatorInsights (F2 Creator Studio insights, FEATURE_CREATOR_INSIGHTS): the caller's own daily stats
// (users/{uid}/dailyStats, daily_stats.go) over a window of IST days and the window before it, and up to five of the
// caller's posts by lifetime view count (posts owns them: TopPostsReader, the consumer-side seam wired in apiserver).
//
// Reads per call: one range query over 2 x window days (56 at the default 28; one read per stored shard doc, at most
// DailyStatsShards a day) and one top-posts query (at most 15 rows read for 5 returned). Writes none. With
// InsightsDeps.CacheTTL set (apiserver: InsightsCacheTTL), a repeat call for the same uid, window and IST day within the
// TTL is answered from this instance's memory with no reads, so a client looping on the call costs at most one full read
// per instance per TTL instead of one per call (the per-instance rate limit alone let 6 instances x 10/min through).
// Caller only: the service takes the uid from the token, there is no target. The flag is checked before any read.
package identity

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"sync"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cache"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// InsightsCacheTTL is how long apiserver keeps an answer in memory. The chart moves by the day and the client already
// caches for longer, so a minute of staleness is invisible while it caps a looping client's reads.
const InsightsCacheTTL = 60 * time.Second

// InsightsRefreshHeader is the request header of a manual refresh (pull to refresh, the error view's Retry): "1" asks
// for an answer newer than a cached one. It is honoured once per cached answer: an answer that a refresh built is
// served to the next refresh too until the TTL ends, so a client sending it on every call still costs at most two full
// reads per uid, window and instance a TTL.
const InsightsRefreshHeader = "X-Dz-Refresh"

type insightsRefreshKey struct{}

// WithInsightsRefresh marks ctx as a manual refresh (the handler sets it from InsightsRefreshHeader).
func WithInsightsRefresh(ctx context.Context) context.Context {
	return context.WithValue(ctx, insightsRefreshKey{}, true)
}

func isInsightsRefresh(ctx context.Context) bool {
	v, _ := ctx.Value(insightsRefreshKey{}).(bool)
	return v
}

// insightsCacheCapacity bounds the answer cache (one entry per creator, window and day). An entry is about 1 KB at
// the default window, so the cap keeps it near 10 MB per instance.
const insightsCacheCapacity = 10_000

// MaxTopPosts is the length of CreatorInsights.TopPosts.
const MaxTopPosts = 5

// ErrTopPostsUnavailable is what a TopPostsReader answers when its query cannot run yet (Firestore's FAILED_PRECONDITION:
// the composite index is not deployed). GetCreatorInsights then answers with no top posts instead of failing.
var ErrTopPostsUnavailable = errors.New("identity: top posts unavailable")

// TopPost is one of the creator's posts in the top-posts list.
type TopPost struct {
	ID          string
	Text        string
	CreatedAt   time.Time
	ViewCount   int64
	LikeCount   int64
	RepostCount int64
	ReplyCount  int64
	QuoteCount  int64
	// ThumbURL is the thumbnail of its first photo or video, "" for none.
	ThumbURL string
}

// TopPostsReader is the consumer-side seam to posts (identity cannot import posts): uid's visible posts by lifetime
// viewCount, most viewed first, at most limit, none with zero views. ErrTopPostsUnavailable when the query cannot run.
type TopPostsReader interface {
	TopPostsByViews(ctx context.Context, uid string, limit int) ([]TopPost, error)
}

// DailyStatsReader reads a creator's daily stats by day key (*DailyStatsRepo).
type DailyStatsReader interface {
	ReadDailyStats(ctx context.Context, uid string, days []string) ([]DailyStats, error)
}

// InsightsTotals are sums over a window: the window's days are summed as stored (an undo on a later day nets out the
// gain it undoes), then each field is clamped at 0.
type InsightsTotals struct {
	Impressions     int64
	Engagements     int64
	FollowersGained int64
	FollowersLost   int64
}

// CreatorInsights is the answer of GetCreatorInsights.
type CreatorInsights struct {
	WindowDays int
	Current    InsightsTotals
	Previous   InsightsTotals
	// Days are the window's days, oldest first, ending today, each clamped at 0.
	Days     []DailyStats
	TopPosts []TopPost
	// ImpressionsChangePct and EngagementsChangePct are (current - previous) / previous x 100; nil when previous is 0 or
	// the previous window starts before InsightsDeps.StatsSince (an incomplete baseline).
	ImpressionsChangePct *float64
	EngagementsChangePct *float64
}

// CreatorInsightsService serves GetCreatorInsights.
type CreatorInsightsService interface {
	GetCreatorInsights(ctx context.Context, uid string, windowDays int) (CreatorInsights, error)
}

// InsightsDeps are the collaborators of NewCreatorInsights.
type InsightsDeps struct {
	// Flags is FEATURE_CREATOR_INSIGHTS (nil = off for everyone).
	Flags FlagChecker
	Stats DailyStatsReader
	// TopPosts may be nil (no top posts).
	TopPosts TopPostsReader
	// Now is the clock (nil = time.Now).
	Now func() time.Time
	// StatsSince is the IST day key (yyyymmdd) from which users/{uid}/dailyStats is complete in this project
	// (CREATOR_INSIGHTS_STATS_SINCE: the day collection started, or last resumed after the flag was globally off). A
	// previous window that starts before it is incomplete, so no % change is answered. Empty = not configured (% change
	// always answered).
	StatsSince string
	// CacheTTL > 0 keeps each answer in this instance's memory for that long, keyed by uid, window and IST day. Errors
	// are never kept, and the flag is checked before the cache, so turning the flag off takes effect at once. 0 = no
	// cache.
	CacheTTL time.Duration
}

// A refresh can bypass an ordinary read already in flight. The newer successful
// read supersedes the older one even if its cache entry is later evicted.
type insightsFlight struct {
	done       chan struct{}
	out        CreatorInsights
	err        error
	canceled   bool
	superseded bool
}

type insightsLoad struct {
	insightsKey
	refresh bool
}

type creatorInsights struct {
	mu      sync.Mutex
	loading map[insightsLoad]*insightsFlight
	d       InsightsDeps
	answers *cache.LRU[insightsKey, insightsEntry]
}

// insightsEntry is a cached answer and when it was built, by the service's clock (the LRU's own TTL runs on the wall
// clock and only bounds memory; freshness is judged here, so tests can move the clock).
type insightsEntry struct {
	out CreatorInsights
	at  time.Time
	// refreshed: a manual refresh built it, so another refresh gets it too (see InsightsRefreshHeader).
	refreshed bool
}

// insightsKey names one cached answer. day is the IST day key of the request: the window ends today, so a new day is
// a new answer.
type insightsKey struct {
	uid    string
	window int
	day    string
}

// NewCreatorInsights builds the service.
func NewCreatorInsights(d InsightsDeps) CreatorInsightsService {
	s := &creatorInsights{d: d}
	if d.CacheTTL > 0 {
		s.loading = make(map[insightsLoad]*insightsFlight)
		s.answers = cache.New[insightsKey, insightsEntry](insightsCacheCapacity, d.CacheTTL)
	}
	return s
}

// GetCreatorInsights implements CreatorInsightsService.
func (s *creatorInsights) GetCreatorInsights(ctx context.Context, uid string, windowDays int) (CreatorInsights, error) {
	var enabled func(uid, name string) bool
	if s.d.Flags != nil {
		enabled = s.d.Flags.Enabled
	}
	if err := flags.Guard(ctx, enabled, uid, CreatorInsightsFlag); err != nil {
		logger.SetRequestField(ctx, "feature", CreatorInsightsFlag)
		return CreatorInsights{}, flags.DisabledError().WithMeta("feature", CreatorInsightsFlag)
	}
	window, err := insightsWindow(windowDays)
	if err != nil {
		return CreatorInsights{}, err
	}
	if s.d.Stats == nil {
		return CreatorInsights{}, errors.New("identity: creator insights has no stats reader")
	}
	now := time.Now
	if s.d.Now != nil {
		now = s.d.Now
	}
	if s.answers == nil {
		return s.read(ctx, uid, window, now())
	}
	refresh := isInsightsRefresh(ctx)
	for {
		t := now()
		key := insightsKey{uid: uid, window: window, day: StatsDay(t)}
		load := insightsLoad{key, refresh}
		s.mu.Lock()
		if e, ok := s.answers.Get(key); ok && t.Sub(e.at) < s.d.CacheTTL && !t.Before(e.at) && (!refresh || e.refreshed) {
			s.mu.Unlock()
			return e.out, nil
		}
		if f := s.loading[load]; f != nil && !f.superseded {
			s.mu.Unlock()
			select {
			case <-ctx.Done():
				return CreatorInsights{}, ctx.Err()
			case <-f.done:
				// A cancelled leader must not cancel an unrelated request.
				if ctx.Err() == nil && f.canceled {
					continue
				}
				return f.out, f.err
			}
		}
		other := s.loading[insightsLoad{key, !refresh}]
		f := &insightsFlight{done: make(chan struct{})}
		s.loading[load] = f
		s.mu.Unlock()

		// Release waiters even if the RPC panic handler has to take over.
		defer s.finishLoad(ctx, load, t, f, other)
		f.err = errInsightsInterrupted
		f.out, f.err = s.read(ctx, uid, window, t)
		return f.out, f.err
	}
}

var errInsightsInterrupted = errors.New("identity: insights load interrupted")

func isInsightsCanceled(leaderCtx context.Context, err error) bool {
	if err == nil {
		return false
	}
	if leaderCtx.Err() != nil || errors.Is(err, context.Canceled) || errors.Is(err, context.DeadlineExceeded) {
		return true
	}
	var grpcErr interface{ GRPCStatus() *status.Status }
	if errors.As(err, &grpcErr) {
		c := grpcErr.GRPCStatus().Code()
		return c == codes.Canceled || c == codes.DeadlineExceeded
	}
	return false
}

func (s *creatorInsights) finishLoad(leaderCtx context.Context, load insightsLoad, t time.Time, f, older *insightsFlight) {
	f.canceled = isInsightsCanceled(leaderCtx, f.err)
	s.mu.Lock()
	defer s.mu.Unlock()
	defer close(f.done)
	if s.loading[load] == f {
		delete(s.loading, load)
	}
	if f.err != nil || f.superseded {
		return
	}
	if older != nil {
		older.superseded = true
	}
	// All callers treat the shared slices as read-only.
	s.answers.Set(load.insightsKey, insightsEntry{out: f.out, at: t, refreshed: load.refresh})
}

// read builds the answer from Firestore: the daily stats of 2 x window days ending at now's IST day, then the top
// posts.
func (s *creatorInsights) read(ctx context.Context, uid string, window int, now time.Time) (CreatorInsights, error) {
	days := insightsDays(now, 2*window)
	stats, err := s.d.Stats.ReadDailyStats(ctx, uid, days)
	if err != nil {
		return CreatorInsights{}, logger.RedactErr(fmt.Errorf("identity: creator insights: %w", err), uid)
	}
	out := aggregateInsights(stats, window)
	if s.d.StatsSince != "" && len(days) > 0 && days[0] < s.d.StatsSince {
		// yyyymmdd keys order as strings. The previous window predates collection: its totals undercount, so a % change
		// would read as growth that is only missing data.
		out.ImpressionsChangePct, out.EngagementsChangePct = nil, nil
	}
	if s.d.TopPosts != nil {
		top, err := s.d.TopPosts.TopPostsByViews(ctx, uid, MaxTopPosts)
		switch {
		case errors.Is(err, ErrTopPostsUnavailable):
			slog.WarnContext(ctx, "creator_insights_top_posts_unavailable") // the index is missing: no ids, no uid
			top = nil
		case err != nil:
			return CreatorInsights{}, logger.RedactErr(fmt.Errorf("identity: creator insights: top posts: %w", err), uid)
		}
		if len(top) > MaxTopPosts {
			top = top[:MaxTopPosts]
		}
		out.TopPosts = top
	}
	return out, nil
}

// insightsWindow is the request's window: 0 is the default (MaxInsightsWindowDays), 1..MaxInsightsWindowDays is
// accepted, anything else is VALIDATION.
func insightsWindow(n int) (int, error) {
	switch {
	case n == 0:
		return MaxInsightsWindowDays, nil
	case n < 0 || n > MaxInsightsWindowDays:
		return 0, apierr.Validation("window_days", fmt.Sprintf("window_days must be between 1 and %d", MaxInsightsWindowDays))
	}
	return n, nil
}

// insightsDays are the n IST day keys ending with now's, oldest first. IST has no daylight saving, so 24 h steps are
// exact days.
func insightsDays(now time.Time, n int) []string {
	out := make([]string, n)
	for i := range out {
		out[i] = StatsDay(now.Add(-time.Duration(n-1-i) * 24 * time.Hour))
	}
	return out
}

// aggregateInsights splits 2 x window days (oldest first) into the previous and the current window, sums each window's
// days as stored and clamps each total at 0 per field (a like and its undo on a later day of the window cancel out;
// clamping each day first counted the like and dropped the undo), clamps every day of Days at 0 for the chart, and
// computes the % changes. An undo whose gain fell in the previous window still lowers the current one, down to 0. Pure.
func aggregateInsights(stats []DailyStats, window int) CreatorInsights {
	out := CreatorInsights{WindowDays: window}
	split := max(len(stats)-window, 0)
	for i, d := range stats {
		if i < split {
			out.Previous.add(d)
			continue
		}
		out.Current.add(d)
		out.Days = append(out.Days, clampDay(d))
	}
	out.Previous, out.Current = out.Previous.clamped(), out.Current.clamped()
	out.ImpressionsChangePct = changePct(out.Current.Impressions, out.Previous.Impressions)
	out.EngagementsChangePct = changePct(out.Current.Engagements, out.Previous.Engagements)
	return out
}

func clampDay(d DailyStats) DailyStats {
	d.Impressions, d.Engagements = max(d.Impressions, 0), max(d.Engagements, 0)
	d.FollowersGained, d.FollowersLost = max(d.FollowersGained, 0), max(d.FollowersLost, 0)
	return d
}

// clamped is t with every field clamped at 0.
func (t InsightsTotals) clamped() InsightsTotals {
	return InsightsTotals{
		Impressions: max(t.Impressions, 0), Engagements: max(t.Engagements, 0),
		FollowersGained: max(t.FollowersGained, 0), FollowersLost: max(t.FollowersLost, 0),
	}
}

func (t *InsightsTotals) add(d DailyStats) {
	t.Impressions = satAdd(t.Impressions, d.Impressions)
	t.Engagements = satAdd(t.Engagements, d.Engagements)
	t.FollowersGained = satAdd(t.FollowersGained, d.FollowersGained)
	t.FollowersLost = satAdd(t.FollowersLost, d.FollowersLost)
}

// satAdd is a + b saturated at the int64 limits: a wrapped sum would turn a huge total negative, and the clamp would
// then show it as 0.
func satAdd(a, b int64) int64 {
	s := a + b
	switch {
	case a > 0 && b > 0 && s < 0:
		return math.MaxInt64
	case a < 0 && b < 0 && s >= 0:
		return math.MinInt64
	}
	return s
}

// changePct is (cur - prev) / prev x 100, nil when prev is 0 (no baseline).
func changePct(cur, prev int64) *float64 {
	if prev <= 0 {
		return nil
	}
	v := (float64(cur) - float64(prev)) / float64(prev) * 100
	return &v
}
