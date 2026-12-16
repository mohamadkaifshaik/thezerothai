package apiserver

import (
	"testing"

	engagementv1connect "github.com/dzeroth/dzeroth/backend/gen/dzeroth/engagement/v1/engagementv1connect"
)

// TestEngagementDailyCap_OnByDefault: with the default ENGAGEMENT_MUTATIONS_PER_DAY (1000) likes and reposts carry
// the shared engagement_mutation_daily cap, and an explicit 0 turns it off (Engagement audit E-07).
func TestEngagementDailyCap_OnByDefault(t *testing.T) {
	rl := RateLimitConfig(defaultRateLimitCfg())
	for _, p := range engagementMutationProcedures() {
		n, ok := rl.DailyCaps[p]
		if !ok {
			t.Errorf("%s has no daily cap by default, want %q", p, engagementMutationDailyName)
			continue
		}
		if n.Name != engagementMutationDailyName {
			t.Errorf("%s cap name = %q, want %q", p, n.Name, engagementMutationDailyName)
		}
	}

	cfg := defaultRateLimitCfg()
	cfg.RateLimit.EngagementMutationsPerDay = 0
	off := RateLimitConfig(cfg)
	for _, p := range engagementMutationProcedures() {
		if n, ok := off.DailyCaps[p]; ok {
			t.Errorf("%s has daily cap %q with ENGAGEMENT_MUTATIONS_PER_DAY=0, want none", p, n.Name)
		}
	}
}

// TestEngagementDailyCap_SharedWhenSet: a positive ENGAGEMENT_MUTATIONS_PER_DAY puts one counter, named
// engagement_mutation_daily, on LikePost, UnlikePost, RepostPost and UndoRepost, so a like and a repost draw on the
// same daily budget; the other engagement caps are unchanged.
func TestEngagementDailyCap_SharedWhenSet(t *testing.T) {
	cfg := defaultRateLimitCfg()
	cfg.RateLimit.EngagementMutationsPerDay = 3
	rl := RateLimitConfig(cfg)

	procs := engagementMutationProcedures()
	if len(procs) != 4 {
		t.Fatalf("engagementMutationProcedures() = %d procedures, want 4", len(procs))
	}
	first := rl.DailyCaps[procs[0]].Cap
	if first == nil {
		t.Fatalf("%s has no daily cap", procs[0])
	}
	for _, p := range procs {
		n, ok := rl.DailyCaps[p]
		if !ok {
			t.Fatalf("%s has no daily cap", p)
		}
		if n.Name != engagementMutationDailyName {
			t.Errorf("%s cap name = %q, want %q", p, n.Name, engagementMutationDailyName)
		}
		if n.Cap != first {
			t.Errorf("%s does not share the engagement daily counter", p)
		}
	}

	const uid = "user-1"
	for i := 0; i < 3; i++ {
		if !first.Allow(uid) {
			t.Fatalf("call %d refused under a cap of 3", i+1)
		}
	}
	if first.Allow(uid) {
		t.Fatal("fourth call allowed past a cap of 3")
	}

	if got := rl.DailyCaps[engagementv1connect.EngagementServiceRecordPostShareProcedure].Name; got != "shares_daily" {
		t.Errorf("RecordPostShare cap = %q, want shares_daily", got)
	}
	if got := rl.DailyCaps[engagementv1connect.EngagementServiceAddBookmarkProcedure].Name; got != "bookmark_mutation_daily" {
		t.Errorf("AddBookmark cap = %q, want bookmark_mutation_daily", got)
	}
}
