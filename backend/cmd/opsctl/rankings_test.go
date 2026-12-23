package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/rankings"
)

type fakeCityNames struct {
	calls []bool
	res   rankings.CityNamesMigration
}

func (f *fakeCityNames) MigrateCityNames(_ context.Context, dryRun bool) (rankings.CityNamesMigration, error) {
	f.calls = append(f.calls, dryRun)
	return f.res, nil
}

func rankingsRun(f *fakeCityNames, stdin string, args ...string) (int, string) {
	open := func(context.Context, string) (*backends, error) {
		return &backends{cityNames: f, close: func() {}}, nil
	}
	var out, errOut bytes.Buffer
	code := run(context.Background(), append([]string{"rankings"}, args...), strings.NewReader(stdin), &out, &errOut, open, time.Now)
	return code, out.String()
}

func TestRankingsMigrateCity(t *testing.T) {
	f := &fakeCityNames{res: rankings.CityNamesMigration{Profiles: 3, DailyScores: 9, BoardsPending: true}}
	for _, args := range [][]string{{}, {"bogus", "--project", "p"}, {"migrate-city"}, {"migrate-city", "--project", "p", "extra"}} {
		if code, _ := rankingsRun(f, "", args...); code != 2 {
			t.Errorf("rankings %v = %d, want 2", args, code)
		}
	}
	if len(f.calls) != 0 {
		t.Fatalf("a usage error reached the store: %v", f.calls)
	}

	code, out := rankingsRun(f, "", "migrate-city", "--project", "dzeroth-dev", "--dry-run")
	if code != 0 || len(f.calls) != 1 || !f.calls[0] || !strings.Contains(out, "dry-run: would migrate profiles=3 daily_scores=9") {
		t.Fatalf("dry run = %d %v %q", code, f.calls, out)
	}
	if !strings.Contains(out, "run this again after the next daily rollup") {
		t.Fatalf("pending boards are not reported: %q", out)
	}

	// Production needs the typed project id before anything is written.
	if code, _ := rankingsRun(f, "no\n", "migrate-city", "--project", "dzeroth-prod"); code != 1 || len(f.calls) != 1 {
		t.Fatalf("prod without confirmation = %d, calls %v", code, f.calls)
	}
}
