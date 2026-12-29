package identity

import (
	"bytes"
	"encoding/json"
	"log/slog"
	"strings"
	"testing"

	"cloud.google.com/go/firestore"
)

// TestStageDaily_ReportsStagedWrites: every StagedReportEvery writes per audience log one creator_insights_stats_staged
// line (the log-based metric's unit), split by whether the author can see insights; nothing staged, nothing counted.
func TestStageDaily_ReportsStagedWrites(t *testing.T) {
	var buf bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&buf, nil))
	r := NewDailyStatsRepo(&firestore.Client{}, nil).WithStageReport(func(uid string) bool { return uid == "seen" }, log)
	for range StagedReportEvery - 1 {
		r.StageDaily(&statsBatch{}, "seen", "20261115", "k", DailyDelta{Engagements: 1})
		r.StageDaily(&statsBatch{}, "unseen", "20261115", "k", DailyDelta{Engagements: 1})
	}
	r.StageDaily(&statsBatch{}, "unseen", "20261115", "k", DailyDelta{}) // zero delta: not a write
	if buf.Len() != 0 {
		t.Fatalf("logged before %d writes: %s", StagedReportEvery, buf.String())
	}
	r.StageDaily(&statsBatch{}, "unseen", "20261115", "k", DailyDelta{Engagements: 1})
	lines := strings.Split(strings.TrimSpace(buf.String()), "\n")
	if len(lines) != 1 {
		t.Fatalf("lines = %q, want 1", lines)
	}
	var got map[string]any
	if err := json.Unmarshal([]byte(lines[0]), &got); err != nil {
		t.Fatal(err)
	}
	if got["msg"] != StagedReportEvent || got["audience"] != "not_enabled" || got["writes"] != float64(StagedReportEvery) {
		t.Fatalf("line = %v", got)
	}
	r.StageDaily(&statsBatch{}, "seen", "20261115", "k", DailyDelta{Engagements: 1})
	if n := len(strings.Split(strings.TrimSpace(buf.String()), "\n")); n != 2 || !strings.Contains(buf.String(), `"audience":"enabled"`) {
		t.Fatalf("after the enabled batch: %s", buf.String())
	}
	// Without WithStageReport, staging logs nothing and does not panic.
	plain := NewDailyStatsRepo(&firestore.Client{}, nil)
	for range StagedReportEvery {
		plain.StageDaily(&statsBatch{}, "a", "20261115", "k", DailyDelta{Engagements: 1})
	}
}

func TestStageDaily_EstimateCountsAttemptsPerProcess(t *testing.T) {
	var buf bytes.Buffer
	build := func() *DailyStatsRepo {
		return NewDailyStatsRepo(&firestore.Client{}, nil).WithStageReport(func(string) bool { return true }, slog.New(slog.NewTextHandler(&buf, nil)))
	}
	stage := func(r *DailyStatsRepo, count int) {
		for i := 0; i < count; i++ {
			r.StageDaily(&statsBatch{}, "creator", "20261228", "test", DailyDelta{Impressions: 1})
		}
	}
	// Two processes can restart before either reports a full interval.
	stage(build(), StagedReportEvery/2)
	stage(build(), StagedReportEvery/2)
	if buf.Len() != 0 {
		t.Fatal("partial staging intervals must remain local")
	}
	// Discard each fake batch as on failed commits, then retry. No commit
	// succeeded, yet the estimate includes both attempts.
	r := build()
	stage(r, StagedReportEvery/2)
	stage(r, StagedReportEvery-StagedReportEvery/2)
	if n := bytes.Count(buf.Bytes(), []byte(StagedReportEvent)); n != 1 {
		t.Fatalf("got %d staging events, want 1", n)
	}
}
