// outbox_wiring.go composes the durable outbox (pkg/platform/outbox): the one process-wide Outbox, its handler registry
// (post_delete and beacon_cancelled; later kinds register in newOutbox or beside their module), its sweep and its account-deletion step.
//
// The sweep has no Cloud Scheduler job of its own (the free tier holds 3 per billing account and prod keeps the third as
// headroom). It rides the publish-scheduled cron (every 5 min in prod) as a step AFTER the publish sweep, under the
// daily-maintenance status rule: the route's status is the publish sweep's alone, and the outbox step's outcome is for the
// logs. It runs whatever the scheduled-posts kill switch says (it is not a scheduled-posts feature) and is skipped under
// DEGRADED_MODE=readonly (it writes). /internal/cron/outbox-sweep runs it alone, for dev (no Scheduler jobs) and operators.
package apiserver

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"cloud.google.com/go/firestore"

	"github.com/dzeroth/dzeroth/backend/internal/beacons"
	"github.com/dzeroth/dzeroth/backend/internal/messaging"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/mw"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/outbox"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// Time budget of the outbox step inside the publish-scheduled request: the request is cut off at outboxCutoff after it
// started (Cloud Run's request timeout is 30 s); the step gets min(outboxStepMax, what is left) and is skipped below
// outboxStepMin. The standalone route runs it under outboxRouteDeadline.
const (
	outboxCutoff        = 28 * time.Second
	outboxStepMax       = 6 * time.Second
	outboxStepMin       = 3 * time.Second
	outboxRouteDeadline = 25 * time.Second
	outboxSweepOp       = "cron/outbox-sweep"
	// outboxBatch is about what one step gets through: 8 items at a time, a tenth of a second each, for outboxStepMax. What
	// it does not get to stays due.
	outboxBatch = 400
)

// newOutbox builds the process's outbox over client and registers every kind's handler: post_delete, and
// beacon_cancelled (beaconCancel, beacons.NewCancelOutboxHandler: re-reads the accepted list and re-emits the notices).
// now nil means time.Now (tests pass a clock).
func newOutbox(client *firestore.Client, postDeleteJobs posts.PostDeleteJobs, beaconCancel outbox.Handler, log *slog.Logger, now func() time.Time) (*outbox.Outbox, error) {
	ob := outbox.New(client, outbox.Config{Now: now, BatchSize: outboxBatch, OnStuck: stuckReporter(log)})
	if err := ob.Handle(posts.PostDeleteOutboxKind, postDeleteOutboxHandler(postDeleteJobs, log)); err != nil {
		return nil, fmt.Errorf("outbox: %w", err)
	}
	if err := ob.Handle(beacons.CancelOutboxKind, beaconCancel); err != nil {
		return nil, fmt.Errorf("outbox: %w", err)
	}
	return ob, nil
}

// postDeleteOutboxHandler republishes a deleted post's post_delete job through the same PostDeleted DeletePost calls. The
// job's media, engagement and pin steps all re-check that the post is gone and are idempotent, so a republish of an item
// whose inline publish did go through (a lost Done) is a harmless duplicate.
func postDeleteOutboxHandler(jobs posts.PostDeleteJobs, log *slog.Logger) outbox.Handler {
	return func(ctx context.Context, it outbox.Item) error {
		w, err := posts.DecodePostDeleteWork(it.Payload)
		if err != nil {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_payload", "uid_hash", logger.HashUID(it.UID)}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		if err := jobs.PostDeleted(ctx, w.UID, w.PostID, w.MediaIDs); err != nil {
			return logger.RedactErr(fmt.Errorf("post_delete republish: %w", err), w.UID)
		}
		return nil
	}
}

// emptyGroupKind is the outbox item that deletes a group chat nobody is in any more; its key is the group id.
const emptyGroupKind = "group_empty"

// registerEmptyGroupCleanup stages an item when the last member leaves a group and deletes the group from the sweep. The
// request that emptied it deletes it too, so the item usually finds nothing; it is for a long group or a lost request.
func registerEmptyGroupCleanup(ob *outbox.Outbox, repo *messaging.FirestoreRepo, log *slog.Logger) error {
	repo.SetEmptyGroupCleanup(func(b store.Batch, gid, uid string) error {
		return ob.Stage(b, outbox.Entry{Kind: emptyGroupKind, Key: gid, UID: uid})
	})
	return ob.Handle(emptyGroupKind, func(ctx context.Context, it outbox.Item) error {
		if !messaging.ValidID(it.Key) {
			log.WarnContext(ctx, "outbox_item_dropped", append([]any{"kind", it.Kind, "reason", "malformed_key"}, logger.TraceAttrs(ctx)...)...)
			return nil
		}
		return repo.DeleteEmptyGroup(ctx, it.Key)
	})
}

// stuckReporter is Config.OnStuck: one `outbox_item_stuck` ERROR line (kind, uid_hash and the scrubbed cause, never the
// key) and one Error Reporting entry per item that crossed the attempt threshold, on the Sweep and the RunNow path alike.
func stuckReporter(log *slog.Logger) func(ctx context.Context, st outbox.StuckItem) {
	return func(ctx context.Context, st outbox.StuckItem) {
		log.ErrorContext(ctx, "outbox_item_stuck", append([]any{"kind", st.Kind, "uid_hash", st.UIDHash, "cause", st.Cause}, logger.TraceAttrs(ctx)...)...)
		mw.ReportError(ctx, log.With(logger.TraceAttrs(ctx)...), outboxSweepOp, fmt.Errorf("outbox: %s item reached the attempt threshold: %s", st.Kind, st.Cause))
	}
}

// outboxSweeper is the one method of *outbox.Outbox the step needs.
type outboxSweeper interface {
	Sweep(ctx context.Context) (outbox.Result, error)
}

// outboxSweepStep runs one sweep and writes its one `outbox_sweep` line (counts only), one `outbox_item_error` WARN per
// (kind, outcome) with the first scrubbed cause and the count, and an Error Reporting entry for a failed due query or a
// panic. Stuck items are reported by stuckReporter (Config.OnStuck). Its error is the due query's (or the panic's).
type outboxSweepStep struct {
	sweeper  outboxSweeper
	readOnly bool
	log      *slog.Logger
}

func (s outboxSweepStep) run(ctx context.Context) (err error) {
	if s.readOnly || ctx.Err() != nil {
		reason := "readonly"
		if ctx.Err() != nil {
			reason = "deadline"
		}
		attrs := append(outbox.Result{}.LogAttrs(), "outcome", "skipped", "reason", reason)
		s.log.InfoContext(ctx, "outbox_sweep", append(attrs, logger.TraceAttrs(ctx)...)...)
		return nil
	}
	reporter := s.log.With(logger.TraceAttrs(ctx)...)
	defer func() {
		if v := recover(); v != nil {
			err = panicError{v}
			mw.ReportError(ctx, reporter, outboxSweepOp, err)
		}
	}()
	started := time.Now()
	res, err := s.sweeper.Sweep(ctx)
	for _, e := range res.Errors {
		s.log.WarnContext(ctx, "outbox_item_error", append([]any{"kind", e.Kind, "outcome", e.Outcome, "count", e.Count, "cause", e.Cause}, logger.TraceAttrs(ctx)...)...)
	}
	attrs := append(res.LogAttrs(), "latency_ms", time.Since(started).Milliseconds())
	if err != nil {
		s.log.WarnContext(ctx, "outbox_sweep", append(append(attrs, "outcome", "error"), logger.TraceAttrs(ctx)...)...)
		mw.ReportError(ctx, reporter, outboxSweepOp, logger.ScrubErr(err))
		return err
	}
	s.log.InfoContext(ctx, "outbox_sweep", append(append(attrs, "outcome", res.Outcome()), logger.TraceAttrs(ctx)...)...)
	return nil
}

// withOutboxSweep runs inner (the publish-scheduled sweep) through a status-capturing writer, then the outbox step with
// min(outboxStepMax, outboxCutoff - elapsed), then writes inner's captured response. A non-POST goes to inner alone.
func withOutboxSweep(inner http.Handler, step outboxSweepStep, projectID string, now func() time.Time) http.Handler {
	return withCronStep(inner, cronStepBudget{event: "outbox_sweep", cutoff: outboxCutoff, max: outboxStepMax, min: outboxStepMin}, step.run, step.log, projectID, now)
}

// outboxSweepHandler is /internal/cron/outbox-sweep: POST only, a 25 s deadline, 204, or 500 when the due query failed
// (nothing was processed, so a retry is harmless).
func outboxSweepHandler(step outboxSweepStep, log *slog.Logger, projectID string) http.Handler {
	return cronStepHandler(step.run, outboxSweepOp, outboxRouteDeadline, log, projectID)
}

// cronStepBudget is the time budget of a step that rides another cron route: it gets min(max, cutoff - elapsed) and is
// skipped (one `event` line, outcome skipped_deadline, at skipLevel: the zero value is Info) below min.
type cronStepBudget struct {
	event     string
	cutoff    time.Duration
	max, min  time.Duration
	skipLevel slog.Level
}

// withCronStep runs inner through a status-capturing writer, then run under the budget, then writes inner's captured
// response: the route's status is inner's alone. A non-POST goes to inner alone.
func withCronStep(inner http.Handler, b cronStepBudget, run func(context.Context) error, log *slog.Logger, projectID string, now func() time.Time) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			inner.ServeHTTP(w, r)
			return
		}
		started := now()
		rec := &statusRecorder{header: http.Header{}}
		inner.ServeHTTP(rec, r)

		ctx := logger.WithTrace(r.Context(), logger.TraceFromRequest(r, projectID))
		if left := b.cutoff - now().Sub(started); left < b.min {
			attrs := []any{"outcome", "skipped_deadline", "left_ms", left.Milliseconds()}
			if b.event == "outbox_sweep" {
				attrs = append(outbox.Result{}.LogAttrs(), "outcome", "skipped", "reason", "deadline", "left_ms", left.Milliseconds())
			}
			log.Log(ctx, b.skipLevel, b.event, append(attrs, logger.TraceAttrs(ctx)...)...)
		} else {
			sctx, cancel := context.WithTimeout(ctx, min(b.max, left))
			_ = run(sctx) // logged and reported by run; never the route's status
			cancel()
		}
		rec.replay(w)
	})
}

// cronStepHandler is a standalone cron route for a step: POST only, the deadline, 204, or 500 when run failed.
func cronStepHandler(run func(context.Context) error, op string, deadline time.Duration, log *slog.Logger, projectID string) http.Handler {
	return mw.RecoverHTTP(log, projectID, op, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		ctx, cancel := context.WithTimeout(logger.WithTrace(r.Context(), logger.TraceFromRequest(r, projectID)), deadline)
		defer cancel()
		if err := run(ctx); err != nil {
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}))
}
