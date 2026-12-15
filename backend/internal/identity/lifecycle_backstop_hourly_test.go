package identity

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"testing"
	"time"
)

// TestHourlyBackstop (audit P2-4): the hourly run republishes a stuck deletion like the daily one, under its own
// account_job name so it never feeds the daily heartbeat metric, and an error is a WARN that the caller ignores.
func TestHourlyBackstop(t *testing.T) {
	t.Run("republishes a stuck deletion and logs backstop_hourly", func(t *testing.T) {
		h := newHarness(t)
		p := h.seedDeleting("stuck", "Stuck", 3*time.Hour)
		p.DeletionJob = &DeletionJob{Seq: 4, ProgressAt: h.clock.Now().Add(-2 * time.Hour)}
		h.repo.seed(p)
		if err := h.l.HourlyBackstop(context.Background()); err != nil {
			t.Fatal(err)
		}
		if h.pub.count() != 1 || h.pub.msgs[0] != (JobMessage{Kind: JobKindAccountDelete, UID: "stuck", Seq: 4}) {
			t.Errorf("published %+v", h.pub.msgs)
		}
		lines := h.logs.records("account_job")
		if len(lines) != 1 || lines[0]["account_job"] != "backstop_hourly" || lines[0]["outcome"] != "ok" {
			t.Errorf("lines = %v, want one account_job=backstop_hourly outcome=ok", lines)
		}
		if h.log.count("auth.") != 0 {
			t.Error("the backstop must never call Firebase Auth")
		}
	})
	t.Run("an error is a WARN, not an Error Reporting entry", func(t *testing.T) {
		h := newHarness(t)
		h.repo.failOnce["ListDeleting"] = errors.New("firestore down")
		if err := h.l.HourlyBackstop(context.Background()); err == nil {
			t.Fatal("want the error back")
		}
		out := h.logs.String()
		if strings.Contains(out, "ReportedErrorEvent") || !strings.Contains(out, `"outcome":"error"`) {
			t.Errorf("log = %s", out)
		}
	})
}

// TestOverdueDeletions (audit P1-3): a deletion still in progress 24 h after the request reaches Error Reporting from
// the daily run with a count and no uid; the hourly run only logs the count; a failed count never fails the backstop.
func TestOverdueDeletions(t *testing.T) {
	t.Run("daily run reports an overdue deletion without a uid", func(t *testing.T) {
		h := newHarness(t)
		h.seedDeleting("overdue-uid-1", "Late", 25*time.Hour)
		h.seedDeleting("fresh-uid-2", "Fresh", time.Hour)
		rec := newRecorder()
		h.l.CronHandler().ServeHTTP(rec, newRequest(http.MethodPost))
		if rec.Code != http.StatusNoContent {
			t.Fatalf("status = %d, want 204 (an overdue deletion does not fail the run)", rec.Code)
		}
		out := h.logs.String()
		if !strings.Contains(out, "account_delete_overdue") || !strings.Contains(out, "ReportedErrorEvent") {
			t.Errorf("no account_delete_overdue report: %s", out)
		}
		if strings.Contains(out, "overdue-uid-1") {
			t.Errorf("the report carries a raw uid: %s", out)
		}
		lines := h.logs.records("account_job")
		if len(lines) != 1 || lines[0]["deletions_overdue"] != float64(1) {
			t.Errorf("lines = %v, want deletions_overdue=1", lines)
		}
	})
	t.Run("hourly run logs the count without reporting", func(t *testing.T) {
		h := newHarness(t)
		h.seedDeleting("overdue-uid-1", "Late", 25*time.Hour)
		if err := h.l.HourlyBackstop(context.Background()); err != nil {
			t.Fatal(err)
		}
		if strings.Contains(h.logs.String(), "ReportedErrorEvent") {
			t.Errorf("the hourly run reported: %s", h.logs.String())
		}
		if lines := h.logs.records("account_job"); len(lines) != 1 || lines[0]["deletions_overdue"] != float64(1) {
			t.Errorf("lines = %v, want deletions_overdue=1", lines)
		}
	})
	t.Run("nothing overdue reports nothing", func(t *testing.T) {
		h := newHarness(t)
		h.seedDeleting("fresh-uid-2", "Fresh", 23*time.Hour)
		rec := newRecorder()
		h.l.CronHandler().ServeHTTP(rec, newRequest(http.MethodPost))
		if strings.Contains(h.logs.String(), "account_delete_overdue") {
			t.Errorf("reported a deletion inside the 24 h window: %s", h.logs.String())
		}
	})
	t.Run("a failed count is a WARN and the run still succeeds", func(t *testing.T) {
		h := newHarness(t)
		h.repo.failOnce["CountOverdueDeletions"] = errors.New("firestore down")
		rec := newRecorder()
		h.l.CronHandler().ServeHTTP(rec, newRequest(http.MethodPost))
		if rec.Code != http.StatusNoContent {
			t.Errorf("status = %d, want 204", rec.Code)
		}
		if !strings.Contains(h.logs.String(), "account_delete_overdue_count_failed") {
			t.Errorf("log = %s", h.logs.String())
		}
	})
}
