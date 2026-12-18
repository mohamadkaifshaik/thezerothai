package apiserver

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
)

type blockingSweeper struct {
	gotDeadline time.Duration
}

func (b *blockingSweeper) Sweep(ctx context.Context) (posts.SweepResult, error) {
	if dl, ok := ctx.Deadline(); ok {
		b.gotDeadline = time.Until(dl)
	}
	return posts.SweepResult{Outcome: posts.SweepOK}, nil
}

type budgetOutboxSweeper struct{ ran bool }

func (f *budgetOutboxSweeper) Sweep(_ context.Context) (outbox.Result, error) {
	f.ran = true
	return outbox.Result{}, nil
}

type fakeTrendsStep struct{ ran bool }

func (f *fakeTrendsStep) Refresh(_ context.Context) error {
	f.ran = true
	return nil
}

func TestPublishScheduledChain_PerStepTimeBudgetPreventsStarvation(t *testing.T) {
	log := slog.New(slog.NewJSONHandler(io.Discard, nil))
	sw := &blockingSweeper{}
	ob := &budgetOutboxSweeper{}
	bill := &fakeTrendsStep{}

	// Simulate publish-scheduled consuming its full 10s budget: 18s remain out of 28s,
	// so both outbox-sweep (max 6s) and billing-webhooks (max 12s, >10s provider budget) still run.
	base := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	elapsed := time.Duration(0)
	clock := func() time.Time { return base.Add(elapsed) }

	inner := posts.NewSweepHandlerWithDeadline(sw, log, "demo-project", 10*time.Second)
	withSimulatePublish := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		inner.ServeHTTP(w, r)
		elapsed += 10 * time.Second
	})
	chain := withBillingRecoveryClock(
		withOutboxSweep(withSimulatePublish, outboxSweepStep{sweeper: ob, log: log}, "demo-project", clock),
		bill,
		log,
		clock,
	)

	req := httptest.NewRequest(http.MethodPost, "/internal/cron/publish-scheduled", nil)
	rec := httptest.NewRecorder()
	chain.ServeHTTP(rec, req)

	if rec.Code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204", rec.Code)
	}
	if sw.gotDeadline <= 0 || sw.gotDeadline > 10*time.Second {
		t.Fatalf("publish sweep deadline = %v, want (0, 10s]", sw.gotDeadline)
	}
	if !ob.ran {
		t.Fatalf("expected outbox-sweep to run after 12s publish sweep")
	}
	if !bill.ran {
		t.Fatalf("expected billing-webhooks recovery to run after outbox-sweep")
	}
}
