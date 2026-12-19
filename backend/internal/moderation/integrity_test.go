package moderation

import (
	"testing"
	"time"
)

func TestReporterStats_ApplyOutcomeAndWeight(t *testing.T) {
	now := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	st := ReporterStats{}
	if got := EffectiveReporterWeight(ReporterOlder, st.ReliabilityWeight); got != 1.0 {
		t.Fatalf("default weight = %v, want 1.0", got)
	}
	st.ApplyOutcome(true, now)
	if st.ReliabilityWeight != 1.1 || st.UpheldCount != 1 {
		t.Fatalf("after upheld: %+v", st)
	}
	st.ApplyOutcome(false, now)
	if st.ReliabilityWeight != 0.95 || st.DismissedCount != 1 {
		t.Fatalf("after dismissed: %+v", st)
	}
	// Clamped lower bound.
	for i := 0; i < 20; i++ {
		st.ApplyOutcome(false, now)
	}
	if st.ReliabilityWeight != minReliability {
		t.Fatalf("clamped min = %v, want %v", st.ReliabilityWeight, minReliability)
	}
	if got := EffectiveReporterWeight(ReporterUnderDay, st.ReliabilityWeight); got != 0.02 {
		t.Fatalf("young low-reliability weight = %v, want 0.02", got)
	}
}

func TestClusterSummary_RecordDetectsBurstAndDedupsHashes(t *testing.T) {
	var cs ClusterSummary
	t0 := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	cs.Record("dev1", "sub1", ReporterUnderDay, t0)
	cs.Record("dev1", "sub1", ReporterUnderWeek, t0.Add(30*time.Second))
	cs.Record("dev2", "sub1", ReporterOlder, t0.Add(1*time.Minute))

	if cs.UniqueDevices != 2 || cs.UniqueSubnets != 1 {
		t.Fatalf("unique devices/subnets = %d/%d, want 2/1", cs.UniqueDevices, cs.UniqueSubnets)
	}
	if cs.YoungAccountCount != 2 {
		t.Fatalf("young account count = %d, want 2", cs.YoungAccountCount)
	}
	if cs.BurstCount5m != 3 || cs.LastBurstAt == nil {
		t.Fatalf("expected burst_count_5m=3 and non-nil LastBurstAt: %+v", cs)
	}
	// After 5 minutes, burst window resets.
	cs.Record("dev3", "sub2", ReporterOlder, t0.Add(6*time.Minute))
	if cs.BurstCount5m != 1 {
		t.Fatalf("expected burst window reset to 1, got %d", cs.BurstCount5m)
	}
}

func TestCase_AddReportWithWeight(t *testing.T) {
	var c Case
	now := time.Date(2026, 12, 19, 12, 0, 0, 0, time.UTC)
	c.addReportWithWeight(ReasonSpam, ReporterOlder, 0.2, true, now, nil)
	if c.Weighted != 0.2 || c.ReporterCount != 1 {
		t.Fatalf("weighted=%v reporters=%d, want 0.2 / 1", c.Weighted, c.ReporterCount)
	}
}
