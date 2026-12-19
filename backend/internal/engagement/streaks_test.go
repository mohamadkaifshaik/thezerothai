package engagement

import (
	"testing"
	"time"
)

func TestUsefulStreak_ConsecutiveAndIdempotent(t *testing.T) {
	var s UsefulStreak
	day1 := time.Date(2026, 12, 14, 10, 0, 0, 0, time.UTC) // Monday
	if !s.ApplyUsefulAction(day1, UsefulActionSourcedPost) {
		t.Fatal("expected day 1 to change streak")
	}
	if s.CurrentStreak != 1 || s.LongestStreak != 1 {
		t.Fatalf("unexpected day 1 streak: %+v", s)
	}
	// Same day is idempotent.
	if s.ApplyUsefulAction(day1.Add(2*time.Hour), UsefulActionStoryNode) {
		t.Fatal("expected same-day action to be idempotent")
	}
	if s.CurrentStreak != 1 {
		t.Fatalf("expected streak to stay 1, got %d", s.CurrentStreak)
	}
	// Consecutive day increments.
	day2 := day1.AddDate(0, 0, 1)
	if !s.ApplyUsefulAction(day2, UsefulActionChallengeResolved) {
		t.Fatal("expected day 2 to change streak")
	}
	if s.CurrentStreak != 2 || s.LongestStreak != 2 {
		t.Fatalf("unexpected day 2 streak: %+v", s)
	}
}

func TestUsefulStreak_WeeklyGraceDayAndRepair(t *testing.T) {
	var s UsefulStreak
	day1 := time.Date(2026, 12, 14, 10, 0, 0, 0, time.UTC) // Monday
	s.ApplyUsefulAction(day1, UsefulActionSourcedPost)

	// Skip Tuesday, contribute Wednesday (delta == 2) => consumes weekly grace day.
	day3 := day1.AddDate(0, 0, 2)
	s.ApplyUsefulAction(day3, UsefulActionStoryNode)
	if !s.GraceUsedThisWeek || s.CurrentStreak != 2 {
		t.Fatalf("expected weekly grace day consumed and streak=2, got %+v", s)
	}

	// Skip Thursday & Friday, check read-time view on Saturday (delta == 3) => repair available.
	day6 := day3.AddDate(0, 0, 3)
	view := s.EvaluateAt(day6)
	if !view.RepairAvailable || view.CurrentStreak != 2 {
		t.Fatalf("expected repair available on 2-day miss, got %+v", view)
	}

	// Contributing repairs the streak smoothly.
	s.ApplyUsefulAction(day6, UsefulActionSourcedPost)
	if s.CurrentStreak != 3 || s.RepairAvailable {
		t.Fatalf("expected repaired streak=3, got %+v", s)
	}

	// Long gap (5 days) gently restarts at 1 while preserving longestStreak.
	day11 := day6.AddDate(0, 0, 5)
	s.ApplyUsefulAction(day11, UsefulActionSourcedPost)
	if s.CurrentStreak != 1 || s.LongestStreak != 3 {
		t.Fatalf("expected gentle restart to 1 with longest=3, got %+v", s)
	}
}
