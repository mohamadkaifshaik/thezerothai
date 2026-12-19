package identity

import (
	"context"
	"net/http"
	"strings"
	"testing"
	"time"
)

// stallingStep is an eraser whose every call uses up the work budget: it fails like a call that hit its deadline, or,
// once fixed, deletes a page and asks for another call.
type stallingStep struct {
	clock *fakeClock
	fixed bool
	calls int
}

func (s *stallingStep) Name() string { return "posts" }

func (s *stallingStep) Run(context.Context, string, []byte) ([]byte, bool, error) {
	s.calls++
	s.clock.Advance(30 * time.Second)
	if !s.fixed {
		return nil, false, context.DeadlineExceeded
	}
	return []byte("1"), false, nil
}

func seedStalled(t *testing.T, h *harness, stalls int) (Profile, *stallingStep) {
	t.Helper()
	step := &stallingStep{clock: h.clock}
	if err := h.l.RegisterEraser(BeforeIdentity, step); err != nil {
		t.Fatal(err)
	}
	p := h.seedDeleting("u1", "Alice", 10*time.Minute) // past the 120 s gate
	p.DeletionJob = &DeletionJob{Seq: 3, Step: "posts", ProgressAt: p.DeletionRequestedAt, Stalls: stalls}
	h.repo.seed(p)
	return p, step
}

// TestJobs_StallKeepsProgressAt (audit P1-3): a delivery in which no step call succeeds is not progress. It keeps the
// old progressAt (so the backstop and a DeleteAccount replay see the job as stuck) and counts a stall.
func TestJobs_StallKeepsProgressAt(t *testing.T) {
	h := newHarness(t)
	p, _ := seedStalled(t, h, 0)
	if code := h.deliver(JobMessage{Kind: JobKindAccountDelete, UID: "u1", Seq: 3}, 1); code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204", code)
	}
	got, _ := h.repo.user("u1")
	j := got.DeletionJob
	if j == nil || j.Seq != 4 || j.Step != "posts" || j.Stalls != 1 || !j.ProgressAt.Equal(p.DeletionJob.ProgressAt) {
		t.Fatalf("saved job = %+v, want seq 4, stalls 1, progressAt unchanged %v", j, p.DeletionJob.ProgressAt)
	}
	if h.pub.count() != 1 || h.pub.msgs[0].Seq != 4 {
		t.Errorf("published %+v, want the continuation seq 4", h.pub.msgs)
	}
}

// TestJobs_StallLimitParks (audit P1-3): at deletionStallLimit stalls in a row the chain stops publishing and reports
// account_delete_stalled without the uid; the saved state waits for the backstop.
func TestJobs_StallLimitParks(t *testing.T) {
	h := newHarness(t)
	seedStalled(t, h, deletionStallLimit-1)
	if code := h.deliver(JobMessage{Kind: JobKindAccountDelete, UID: "u1", Seq: 3}, 1); code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204 (parked, not retried)", code)
	}
	if h.pub.count() != 0 {
		t.Errorf("a parked job published %+v", h.pub.msgs)
	}
	got, _ := h.repo.user("u1")
	if got.DeletionJob == nil || got.DeletionJob.Stalls != deletionStallLimit || got.DeletionJob.Seq != 4 {
		t.Errorf("saved job = %+v", got.DeletionJob)
	}
	out := h.logs.String()
	if !strings.Contains(out, "account_delete_stalled") || !strings.Contains(out, "ReportedErrorEvent") {
		t.Errorf("no account_delete_stalled report: %s", out)
	}
	if strings.Contains(out, `"u1"`) {
		t.Errorf("the report carries the raw uid: %s", out)
	}

	// The backstop finds it once progressAt is an hour old, and a delivery that succeeds resets the count.
	h.clock.Advance(time.Hour)
	if res, err := h.l.Backstop(context.Background()); err != nil || res.DeletionsRepublished != 1 {
		t.Fatalf("Backstop = %+v, %v; want the parked job republished", res, err)
	}
}

// TestJobs_ProgressResetsStalls: one successful step call moves progressAt to now and clears the stall count.
func TestJobs_ProgressResetsStalls(t *testing.T) {
	h := newHarness(t)
	_, step := seedStalled(t, h, deletionStallLimit+3)
	step.fixed = true
	if code := h.deliver(JobMessage{Kind: JobKindAccountDelete, UID: "u1", Seq: 3}, 1); code != http.StatusNoContent {
		t.Fatalf("status = %d, want 204", code)
	}
	got, _ := h.repo.user("u1")
	if j := got.DeletionJob; j == nil || j.Stalls != 0 || string(j.Checkpoint) != "1" || !j.ProgressAt.After(got.DeletionRequestedAt) {
		t.Errorf("saved job = %+v, want stalls 0, checkpoint 1 and progressAt moved", j)
	}
	if h.pub.count() != 1 {
		t.Errorf("published %d, want the chain to resume", h.pub.count())
	}
}

// mismatchErr is a permanent eraser error, shaped like billing's binding mismatch.
type mismatchErr struct{}

func (mismatchErr) Error() string       { return "binding mismatch for u1" }
func (mismatchErr) PermanentStepError() {}

type mismatchStep struct{ calls int }

func (s *mismatchStep) Name() string { return "billing_bindings" }
func (s *mismatchStep) Run(context.Context, string, []byte) ([]byte, bool, error) {
	s.calls++
	return nil, false, mismatchErr{}
}

// TestJobs_PermanentStepErrorIsQuarantined (audit P2-10): a step error no retry can fix is reported once and skipped,
// so the rest of the deletion finishes instead of retrying until the job dead-letters.
func TestJobs_PermanentStepErrorIsQuarantined(t *testing.T) {
	h := newHarness(t)
	h.seedActive("u1", "Alice")
	step := &mismatchStep{}
	if err := h.l.RegisterEraser(BeforeIdentity, step); err != nil {
		t.Fatal(err)
	}
	if _, err := h.l.DeleteAccount(context.Background(), "u1", delKey); err != nil {
		t.Fatal(err)
	}
	h.drain(40)
	if _, ok := h.repo.user("u1"); ok {
		t.Fatal("users/u1 survived: the quarantined step blocked the deletion")
	}
	if step.calls != 1 {
		t.Errorf("step calls = %d, want 1 (no retries of a permanent error)", step.calls)
	}
	out := h.logs.String()
	if !strings.Contains(out, "account_delete_step_quarantined") || !strings.Contains(out, "billing_bindings") || !strings.Contains(out, "ReportedErrorEvent") {
		t.Errorf("no quarantine report: %s", out)
	}
	if strings.Contains(out, `"u1"`) || strings.Contains(out, "for u1") {
		t.Errorf("the report carries the raw uid: %s", out)
	}
}
