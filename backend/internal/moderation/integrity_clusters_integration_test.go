//go:build integration

package moderation

import (
	"context"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/quota"
)

func TestListOpenClusters(t *testing.T) {
	c := newTestClient(t)
	repo := NewFirestoreRepo(c, quota.New(c))
	ctx := context.Background()
	t0 := time.Date(2026, 12, 1, 9, 0, 0, 0, time.UTC)
	for id, d := range map[string]caseDoc{
		"low":     {State: string(CaseStatePending), Priority: 1, FirstReportedAt: t0},
		"newer":   {State: string(CaseStatePending), Priority: 9, FirstReportedAt: t0.Add(time.Hour)},
		"older":   {State: string(CaseStatePending), Priority: 9, FirstReportedAt: t0},
		"claimed": {State: string(CaseStateInReview), Priority: 99, FirstReportedAt: t0},
	} {
		if _, err := c.Collection(casesCollection).Doc(id).Set(ctx, d); err != nil {
			t.Fatal(err)
		}
	}
	got, err := repo.ListOpenClusters(ctx, 10)
	if err != nil {
		t.Fatal(err)
	}
	var ids []string
	for _, cs := range got {
		ids = append(ids, cs.ID)
	}
	if len(ids) != 3 || ids[0] != "older" || ids[1] != "newer" || ids[2] != "low" {
		t.Errorf("order = %v, want [older newer low]", ids)
	}

	// A failed query must not read as "no open clusters".
	gone, cancel := context.WithCancel(ctx)
	cancel()
	if got, err := repo.ListOpenClusters(gone, 10); err == nil {
		t.Errorf("a failed query answered %v with no error", got)
	}
}
