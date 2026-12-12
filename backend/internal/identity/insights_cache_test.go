package identity

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	identityv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/identity/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// cachedInsights is newInsights with the answer cache on and a movable clock.
func cachedInsights(st *fakeDailyStats, tp *fakeTopPosts, fl insightsFlags, now *time.Time) CreatorInsightsService {
	d := InsightsDeps{Flags: fl, Stats: st, CacheTTL: InsightsCacheTTL, Now: func() time.Time { return *now }}
	if tp != nil {
		d.TopPosts = tp
	}
	return NewCreatorInsights(d)
}

// TestCreatorInsightsCache_RepeatReadsNothing: a second call for the same uid, window and day inside the TTL is the
// same answer with no stats or top-posts read; after the TTL it reads again.
func TestCreatorInsightsCache_RepeatReadsNothing(t *testing.T) {
	st := &fakeDailyStats{byDay: map[string]DailyStats{StatsDay(insightsNow): {Impressions: 7}}}
	tp := &fakeTopPosts{posts: []TopPost{{ID: "p1", ViewCount: 3}}}
	now := insightsNow
	svc := cachedInsights(st, tp, insightsFlags{"u1": true}, &now)

	first, err := svc.GetCreatorInsights(context.Background(), "u1", 7)
	if err != nil {
		t.Fatal(err)
	}
	now = now.Add(30 * time.Second)
	second, err := svc.GetCreatorInsights(context.Background(), "u1", 7)
	if err != nil {
		t.Fatal(err)
	}
	if len(st.calls) != 1 || len(tp.uids) != 1 {
		t.Fatalf("reads after a repeat inside the TTL: stats %d, top posts %d, want 1 and 1", len(st.calls), len(tp.uids))
	}
	if second.Current != first.Current || len(second.TopPosts) != 1 {
		t.Fatalf("cached answer differs: %+v vs %+v", second, first)
	}
	now = now.Add(InsightsCacheTTL)
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err != nil {
		t.Fatal(err)
	}
	if len(st.calls) != 2 {
		t.Fatalf("stats reads after the TTL = %d, want 2", len(st.calls))
	}
}

// TestCreatorInsightsCache_KeyedByUserWindowAndDay: another caller, another window or the next IST day each read.
func TestCreatorInsightsCache_KeyedByUserWindowAndDay(t *testing.T) {
	st := &fakeDailyStats{}
	now := insightsNow
	svc := cachedInsights(st, nil, insightsFlags{"u1": true, "u2": true}, &now)
	call := func(uid string, window int) {
		t.Helper()
		if _, err := svc.GetCreatorInsights(context.Background(), uid, window); err != nil {
			t.Fatal(err)
		}
	}
	call("u1", 7)
	call("u1", 0) // the default window is 28, not 7
	call("u1", 28)
	call("u2", 7)
	if len(st.calls) != 3 {
		t.Fatalf("stats reads = %d, want 3 (u1/7, u1/28 shared with the default, u2/7)", len(st.calls))
	}
	// 23:59:50 IST, then 20 s later 00:00:10 IST on 16 Nov: inside the TTL, but a new day, so the window moved.
	now = time.Date(2026, 11, 15, 18, 29, 50, 0, time.UTC)
	call("u1", 7)
	prev := len(st.calls)
	now = now.Add(20 * time.Second)
	call("u1", 7)
	if len(st.calls) != prev+1 {
		t.Fatal("a call on the next IST day was served from the previous day's answer")
	}
	if got := st.days[len(st.days)-1]; got[len(got)-1] != StatsDay(now) || StatsDay(now) == StatsDay(insightsNow) {
		t.Fatalf("new-day read ends at %s, want %s", got[len(got)-1], StatsDay(now))
	}
}

// TestCreatorInsightsCache_ErrorsAreNotKept: a failed read is not cached, so the next call reads again and can succeed.
func TestCreatorInsightsCache_ErrorsAreNotKept(t *testing.T) {
	st := &fakeDailyStats{err: errors.New("unavailable")}
	now := insightsNow
	svc := cachedInsights(st, nil, insightsFlags{"u1": true}, &now)
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err == nil {
		t.Fatal("want the read error")
	}
	st.err = nil
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err != nil {
		t.Fatalf("second call after a failure: %v", err)
	}
	if len(st.calls) != 2 {
		t.Fatalf("stats reads = %d, want 2", len(st.calls))
	}
}

// TestCreatorInsightsCache_FlagCheckedFirst: turning the flag off for a caller refuses at once, even with a cached
// answer, and an invalid window is refused without touching the cache.
func TestCreatorInsightsCache_FlagCheckedFirst(t *testing.T) {
	st := &fakeDailyStats{}
	fl := insightsFlags{"u1": true}
	now := insightsNow
	svc := cachedInsights(st, nil, fl, &now)
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err != nil {
		t.Fatal(err)
	}
	fl["u1"] = false
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err == nil {
		t.Fatal("flag off after a cached answer: want FEATURE_DISABLED")
	}
	fl["u1"] = true
	if _, err := svc.GetCreatorInsights(context.Background(), "u1", 99); err == nil {
		t.Fatal("window 99: want VALIDATION")
	}
	if len(st.calls) != 1 {
		t.Fatalf("stats reads = %d, want 1", len(st.calls))
	}
}

// TestCreatorInsightsCache_OffByDefault: without CacheTTL every call reads (the tests and any other caller keep the
// old behavior).
func TestCreatorInsightsCache_OffByDefault(t *testing.T) {
	st := &fakeDailyStats{}
	svc := newInsights(st, nil, "u1")
	for range 2 {
		if _, err := svc.GetCreatorInsights(context.Background(), "u1", 7); err != nil {
			t.Fatal(err)
		}
	}
	if len(st.calls) != 2 {
		t.Fatalf("stats reads = %d, want 2", len(st.calls))
	}
}

// TestCreatorInsightsCache_RefreshReadsOncePerAnswer: a manual refresh skips an answer a plain call cached, and the
// answer it builds serves later refreshes until the TTL ends, so repeating the header costs no extra reads.
func TestCreatorInsightsCache_RefreshReadsOncePerAnswer(t *testing.T) {
	st := &fakeDailyStats{}
	now := insightsNow
	svc := cachedInsights(st, nil, insightsFlags{"u1": true}, &now)
	plain, refresh := context.Background(), WithInsightsRefresh(context.Background())
	call := func(ctx context.Context) {
		t.Helper()
		if _, err := svc.GetCreatorInsights(ctx, "u1", 7); err != nil {
			t.Fatal(err)
		}
	}
	call(plain)
	call(plain)
	if len(st.calls) != 1 {
		t.Fatalf("stats reads after two plain calls = %d, want 1", len(st.calls))
	}
	now = now.Add(5 * time.Second)
	call(refresh)
	if len(st.calls) != 2 {
		t.Fatalf("stats reads after a refresh = %d, want 2 (a refresh skips a plain answer)", len(st.calls))
	}
	now = now.Add(5 * time.Second)
	call(refresh)
	call(plain)
	if len(st.calls) != 2 {
		t.Fatalf("stats reads after a second refresh and a plain call = %d, want 2", len(st.calls))
	}
	now = now.Add(InsightsCacheTTL)
	call(refresh)
	if len(st.calls) != 3 {
		t.Fatalf("stats reads after the TTL = %d, want 3", len(st.calls))
	}
}

// TestServer_GetCreatorInsights_RefreshHeader: X-Dz-Refresh: 1 marks the call as a manual refresh; no header or any
// other value does not.
func TestServer_GetCreatorInsights_RefreshHeader(t *testing.T) {
	rec := &recordingInsights{}
	srv := NewServer(nil, WithCreatorInsights(rec))
	ctx := authn.WithClaims(context.Background(), authn.Claims{UID: "caller"})
	for _, tc := range []struct {
		value string
		want  bool
	}{{"", false}, {"1", true}, {"yes", false}} {
		req := connect.NewRequest(&identityv1.GetCreatorInsightsRequest{WindowDays: 7})
		if tc.value != "" {
			req.Header().Set(InsightsRefreshHeader, tc.value)
		}
		if _, err := srv.GetCreatorInsights(ctx, req); err != nil {
			t.Fatal(err)
		}
		if rec.refresh != tc.want {
			t.Fatalf("header %q: refresh = %v, want %v", tc.value, rec.refresh, tc.want)
		}
	}
}
