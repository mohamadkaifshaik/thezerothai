package media

import (
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// Audit H1: the project-wide monthly Vision ceiling (MEDIA_VISION_UNITS_PER_MONTH).

func wantMonthRefusal(t *testing.T, err error) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) || ae.Code != connect.CodeResourceExhausted || ae.Metadata["limit"] != limitVisionUnitsMonthly {
		t.Fatalf("err = %v, want RESOURCE_EXHAUSTED with limit %s", err, limitVisionUnitsMonthly)
	}
	if want := untilNextMonth(testNow); ae.RetryAfter != want {
		t.Fatalf("retry_after = %v, want %v", ae.RetryAfter, want)
	}
}

func TestMonthCeilingOffByDefault(t *testing.T) {
	e := newEnv(t, envOpts{screenThumb: true})
	e.repo.vision[monthKey(testNow)] = 1_000_000
	tg := e.upload(t, uidA, PurposePost, "a")
	if _, err := e.finalizeErr(t, tg.MediaID); err != nil {
		t.Fatal(err)
	}
	if e.repo.visionReads != 0 {
		t.Fatalf("visionReads = %d, want 0 with the ceiling off", e.repo.visionReads)
	}
}

func TestMonthCeilingRefusesBeforeAnySpend(t *testing.T) {
	e := newEnv(t, envOpts{screenThumb: true, unitsMonth: 900})
	e.repo.vision[monthKey(testNow)] = 899 // 2 more would make 901
	tg := e.upload(t, uidA, PurposePost, "a")
	_, err := e.finalizeErr(t, tg.MediaID)
	wantMonthRefusal(t, err)
	if e.repo.claims != 0 || len(e.mod.calls) != 0 {
		t.Fatalf("claims = %d, vision calls = %d, want none", e.repo.claims, len(e.mod.calls))
	}
	if d := e.repo.docs[tg.MediaID]; d.Status != string(StatusPending) {
		t.Fatalf("doc status = %s, want PENDING", d.Status)
	}
	if got := e.units(); got != 899 {
		t.Fatalf("vision units = %d, want 899 (nothing spent)", got)
	}
}

func TestMonthCeilingAdmitsUpToTheCeiling(t *testing.T) {
	e := newEnv(t, envOpts{screenThumb: true, unitsMonth: 900})
	e.repo.vision[monthKey(testNow)] = 898
	tg := e.upload(t, uidA, PurposePost, "a")
	r, err := e.finalizeErr(t, tg.MediaID)
	if err != nil {
		t.Fatal(err)
	}
	if r.Status != StatusReady {
		t.Fatalf("status = %s, want READY", r.Status)
	}
	if got := e.units(); got != 900 {
		t.Fatalf("vision units = %d, want 900", got)
	}
}

// This instance's own spend counts at once, without waiting for the next read of the counter.
func TestMonthCeilingCountsOwnSpendBetweenReads(t *testing.T) {
	e := newEnv(t, envOpts{screenThumb: true, unitsMonth: 2})
	first := e.upload(t, uidA, PurposePost, "a")
	if _, err := e.finalizeErr(t, first.MediaID); err != nil {
		t.Fatal(err)
	}
	second := e.upload(t, uidA, PurposePost, "b")
	_, err := e.finalizeErr(t, second.MediaID)
	wantMonthRefusal(t, err)
	if e.repo.visionReads != 1 {
		t.Fatalf("visionReads = %d, want 1 (the second check uses the cache)", e.repo.visionReads)
	}
}

// A counter that cannot be read admits (fail open): the claim right after it needs Firestore anyway.
func TestMonthCeilingFailsOpenOnReadError(t *testing.T) {
	e := newEnv(t, envOpts{screenThumb: true, unitsMonth: 1})
	e.repo.readVisionErr = errors.New("firestore down")
	tg := e.upload(t, uidA, PurposePost, "a")
	if _, err := e.finalizeErr(t, tg.MediaID); err != nil {
		t.Fatal(err)
	}
}

func TestUntilNextMonth(t *testing.T) {
	for _, tt := range []struct {
		at   time.Time
		want time.Duration
	}{
		{time.Date(2026, 10, 11, 12, 0, 0, 0, time.UTC), 20*24*time.Hour + 12*time.Hour},
		{time.Date(2026, 12, 31, 23, 0, 0, 0, time.UTC), time.Hour},
		{time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC), 31 * 24 * time.Hour},
	} {
		if got := untilNextMonth(tt.at); got != tt.want {
			t.Errorf("untilNextMonth(%v) = %v, want %v", tt.at, got, tt.want)
		}
	}
}
