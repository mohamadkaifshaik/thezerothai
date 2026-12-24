package rankings

import (
	"context"
	"fmt"
	"testing"
	"time"
)

// What earned the points is counted with them; a day that was scored before counts existed makes the window unknown.
func TestScoreBreakdown_Counts(t *testing.T) {
	like, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "c", ActorUID: "a", ContentID: "1", Kind: EventPostLike})
	plan, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "c", ActorUID: "a", ContentID: "2", Kind: EventPlanCheckIn})
	var day ScoreBreakdown
	day.Add(like.Delta)
	day.Add(like.Delta)
	day.Add(plan.Delta)
	if day.PostsCount != 2 || day.PlansCount != 1 || day.VideosCount != 0 {
		t.Fatalf("counts = %+v", day)
	}
	day.Sub(like.Delta)
	if day.PostsCount != 1 {
		t.Errorf("after a revoke = %d, want 1", day.PostsCount)
	}
	old := ScoreBreakdown{PostsPoints: 10, TotalPoints: 10}
	window := day
	window.Add(old)
	if window.PostsCount != countUnknown || window.PlansCount != 1 {
		t.Errorf("with an old day = %+v, want posts unknown and one plan", window)
	}
	window.Add(like.Delta)
	if window.PostsCount != countUnknown {
		t.Error("unknown became a number again")
	}
	old.Add(like.Delta)
	if old.PostsCount != countUnknown {
		t.Errorf("an old day that goes on = %d, want unknown", old.PostsCount)
	}
	if got := toProtoBreakdown(old).PostsCount; got != 0 {
		t.Errorf("on the wire = %d, want 0 for unknown", got)
	}
}

func TestRollup_PointsToTheNextPlace(t *testing.T) {
	svc, repo := rollupFixture(t, 1, []int{100, 60, 60, 24})
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	key := BoardKey(ScopeCity, "in.hyd", WindowWeek, CategoryAll)
	got := map[string]string{}
	for _, r := range repo.userRanks {
		if r.BoardKey == key {
			got[fmt.Sprint(r.TotalPoints)] = fmt.Sprintf("%d: %d to %d", r.Rank, r.PointsToNext, r.NextRank)
		}
	}
	for points, want := range map[string]string{"100": "1: 0 to 0", "60": "2: 40 to 1", "24": "4: 36 to 2"} {
		if got[points] != want {
			t.Errorf("%s points = %q, want %q", points, got[points], want)
		}
	}
}

// The place in the city is noted once a week, by the first rollup from Monday on, and the last six are kept.
func TestRollup_NotesThePlaceOfEachWeek(t *testing.T) {
	ctx := context.Background()
	svc, repo := rollupFixture(t, 1, []int{100, 60})
	start := svc.now()
	const top = "c00"
	for day := range 60 {
		at := start.AddDate(0, 0, day)
		svc.now = func() time.Time { return at }
		if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: top, ActorUID: "fan", ContentID: fmt.Sprint("day", day), Kind: EventPostLike, At: at}); err != nil {
			t.Fatal(err)
		}
		if _, err := svc.RunRollup(ctx); err != nil {
			t.Fatal(err)
		}
	}
	weeks := repo.weeks[top]
	if len(weeks) != weeksKept {
		t.Fatalf("weeks = %+v", weeks)
	}
	seen := map[string]bool{}
	for i, w := range weeks {
		at, err := time.Parse("20060102", w.Week)
		if err != nil || at.Weekday() != time.Monday {
			t.Errorf("week %q does not start on a Monday", w.Week)
		}
		if seen[w.Week] || (i > 0 && weeks[i-1].Week >= w.Week) {
			t.Errorf("weeks out of order: %+v", weeks)
		}
		seen[w.Week] = true
		if w.Rank < 1 || w.CityCode == "" {
			t.Errorf("week = %+v", w)
		}
	}
}

func TestGetCreatorBreakdown_PlaceAndWeeks(t *testing.T) {
	ctx := context.Background()
	svc, repo := rollupFixture(t, 1, []int{100, 60})
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	var uid string
	for u := range repo.profiles {
		uid = u
	}
	prof := repo.profiles[uid]
	repo.weeks[uid] = []WeekPlace{
		{Week: "20261130", CityCode: "in.other", RegionEpoch: prof.RegionEpoch, Rank: 1},
		{Week: "20261207", CityCode: prof.CityCode, RegionEpoch: "before-the-move", Rank: 1},
		{Week: "20261214", CityCode: prof.CityCode, RegionEpoch: prof.RegionEpoch, Rank: 4},
	}
	month, err := svc.GetCreatorBreakdown(ctx, uid, uid, WindowMonth)
	if err != nil {
		t.Fatal(err)
	}
	if month.Rank < 1 || len(month.Weeks) != 1 || month.Weeks[0].Rank != 4 {
		t.Errorf("month = rank %d, weeks %+v; want a place and only the week of this city and move", month.Rank, month.Weeks)
	}
	week, err := svc.GetCreatorBreakdown(ctx, uid, uid, WindowWeek)
	if err != nil || week.Rank < 1 || len(week.Weeks) != 0 {
		t.Errorf("week = %+v, %v; want no weeks", week, err)
	}
}
