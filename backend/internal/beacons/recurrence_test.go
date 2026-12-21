package beacons

import (
	"context"
	"testing"
	"time"
)

func TestRecurrence_ValidateAndNextOccurrence(t *testing.T) {
	r := Recurrence{
		Frequency: RecurrenceWeekly,
		DayOfWeek: int(time.Wednesday),
		TimeUTC:   "14:30",
	}
	if err := r.Validate(); err != nil {
		t.Fatalf("unexpected validation err: %v", err)
	}
	// Monday 2026-12-14 10:00 UTC -> Wednesday 2026-12-16 14:30 UTC
	mon := time.Date(2026, 12, 14, 10, 0, 0, 0, time.UTC)
	next, err := r.NextOccurrence(mon)
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	want := time.Date(2026, 12, 16, 14, 30, 0, 0, time.UTC)
	if !next.Equal(want) {
		t.Fatalf("got %v, want %v", next, want)
	}

	// Biweekly after exact start time jumps 14 days.
	bi := Recurrence{Frequency: RecurrenceBiweekly, DayOfWeek: int(time.Wednesday), TimeUTC: "14:30"}
	next2, err := bi.NextOccurrence(want)
	if err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	want2 := want.AddDate(0, 0, 14)
	if !next2.Equal(want2) {
		t.Fatalf("got %v, want %v", next2, want2)
	}

	// Invalid time fails validation.
	bad := Recurrence{Frequency: RecurrenceWeekly, DayOfWeek: 1, TimeUTC: "25:00"}
	if err := bad.Validate(); err == nil {
		t.Fatal("expected error for invalid time_utc")
	}
}

type fakeRecurringStore struct{ calls int }

func (f *fakeRecurringStore) MaterializeDue(_ context.Context, _ time.Time, _ int) (int, error) {
	f.calls++
	return 2, nil
}

func TestRecurringSweep_RespectsFlag(t *testing.T) {
	fs := &fakeRecurringStore{}
	sOff := RecurringSweep{Store: fs, GloballyOff: func() bool { return true }}
	if err := sOff.Refresh(context.Background()); err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if fs.calls != 0 {
		t.Fatalf("expected 0 calls when flag off, got %d", fs.calls)
	}
	sOn := RecurringSweep{Store: fs, GloballyOff: func() bool { return false }}
	if err := sOn.Refresh(context.Background()); err != nil {
		t.Fatalf("unexpected err: %v", err)
	}
	if fs.calls != 1 {
		t.Fatalf("expected 1 call when flag on, got %d", fs.calls)
	}
}

func TestBiweeklySweepKeepsAnchor(t *testing.T) {
	anchor := time.Date(2026, 12, 16, 14, 30, 0, 0, time.UTC)
	r := Recurrence{Frequency: RecurrenceBiweekly, DayOfWeek: 3, TimeUTC: "14:30"}
	for _, days := range []int{0, 1, 7, 13, 14, 26, 56} {
		got, err := r.nextAfter(anchor, anchor.AddDate(0, 0, days))
		if want := anchor.AddDate(0, 0, (days/14+1)*14); err != nil || !got.Equal(want) {
			t.Fatalf("day %d: %v %v want %v", days, got, err, want)
		}
	}
}
