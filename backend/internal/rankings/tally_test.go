package rankings

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"testing"
	"time"
)

func give(t *testing.T, svc *Service, creator, actor, content string, kind EventKind, at time.Time) {
	t.Helper()
	if err := svc.RecordEngagement(context.Background(), EngagementInput{CreatorUID: creator, ActorUID: actor, ContentID: content, Kind: kind, At: at}); err != nil {
		t.Fatal(err)
	}
}

func windowTotal(repo *memRepo, uid string, at time.Time, days int) ScoreBreakdown {
	b, _ := repo.GetCreatorWindowScore(context.Background(), uid, RollingDays(at, days))
	return b
}

// A ring of ten friends gives at most 400 points in a week, however much is posted: less than one post 300 people liked.
func TestScoring_AFriendRingIsBounded(t *testing.T) {
	week := func(perDay int, kind EventKind) int64 {
		svc, repo := scoringSvc(t)
		at := svc.now()
		for d := range 7 {
			for p := range perDay {
				for f := range 10 {
					give(t, svc, "u1", fmt.Sprintf("f%d", f), fmt.Sprintf("d%dp%d", d, p), kind, at.AddDate(0, 0, d))
				}
			}
		}
		return windowTotal(repo, "u1", at.AddDate(0, 0, 6), 7).TotalPoints
	}
	for _, c := range []struct {
		perDay int
		kind   EventKind
		want   int64
	}{
		{1, EventPostLike, 140},
		{3, EventPostLike, 400},
		{10, EventPostLike, 400}, // posting more neither helps nor hurts
		{50, EventPostLike, 400},
		{5, EventVideoWatch, 400},
		{3, EventPlanCheckIn, 250}, // one check-in each: a second would pass 40
	} {
		if got := week(c.perDay, c.kind); got != c.want {
			t.Errorf("%d a day of %s = %d, want %d", c.perDay, c.kind, got, c.want)
		}
	}
	svc, repo := scoringSvc(t)
	for f := range 300 {
		give(t, svc, "u1", fmt.Sprintf("f%d", f), "p", EventPostLike, svc.now())
	}
	if got := dayTotal(repo, "u1", svc.now()); got != 600 {
		t.Errorf("one post 300 people liked = %d, want 600", got)
	}
}

// The week is any 7 days, not a calendar week, and room comes back as days leave it.
func TestScoring_PairWeekRolls(t *testing.T) {
	svc, repo := scoringSvc(t)
	at := svc.now()
	for d := range 21 {
		for p := range 3 {
			give(t, svc, "u1", "fan", fmt.Sprintf("d%dp%d", d, p), EventVideoWatch, at.AddDate(0, 0, d))
		}
	}
	for end := range 21 {
		if got := windowTotal(repo, "u1", at.AddDate(0, 0, end), 7).TotalPoints; got > MaxPointsPerActorPerCreatorPerWeek {
			t.Fatalf("7 days ending on day %d = %d, over %d", end, got, MaxPointsPerActorPerCreatorPerWeek)
		}
	}
	if got := windowTotal(repo, "u1", at.AddDate(0, 0, 20), 7).TotalPoints; got != 40 {
		t.Fatalf("third week = %d, want 40", got)
	}
}

// A check-in uses the week's room, not the day's: that person's likes the same day still count.
func TestScoring_CheckInThenLike(t *testing.T) {
	svc, repo := scoringSvc(t)
	at := svc.now()
	give(t, svc, "u1", "fan", "b1", EventPlanCheckIn, at)
	give(t, svc, "u1", "fan", "p1", EventPostLike, at)
	give(t, svc, "u1", "fan", "b2", EventPlanCheckIn, at)
	if got := dayTotal(repo, "u1", at); got != 27 {
		t.Fatalf("check-in, like, second check-in = %d, want 27", got)
	}
}

// Only the best 3 of a day count. When one is deleted the next takes its place.
func TestScoring_BestThreeOfADay(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx, at := context.Background(), svc.now()
	for p, likes := range []int{1, 5, 4, 3, 2} {
		for f := range likes {
			give(t, svc, "u1", fmt.Sprintf("p%df%d", p, f), fmt.Sprintf("p%d", p), EventPostLike, at)
		}
	}
	b := windowTotal(repo, "u1", at, 1)
	if b.TotalPoints != 24 || b.PostsPoints != 24 || b.PostsCount != 12 {
		t.Fatalf("best three = %+v, want 24 points from 12 likes", b)
	}
	if err := svc.RevokeContent(ctx, "p1"); err != nil {
		t.Fatal(err)
	}
	if got := dayTotal(repo, "u1", at); got != 18 {
		t.Fatalf("after the best was deleted = %d, want 18", got)
	}
}

func TestTally_PeopleFollowTheirAwards(t *testing.T) {
	var d DailyScore
	award := func(actor, content string) LedgerEntry {
		p, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "c", ActorUID: actor, ContentID: content, Kind: EventPostLike, At: established})
		d.award(p)
		return LedgerEntry{ActorUID: actor, ContentID: content, Kind: p.Kind, Delta: p.Delta}
	}
	a1, a2 := award("a", "p1"), award("a", "p2")
	award("b", "p1")
	d.revoke(a1)
	if len(d.Tally.People) != 2 || d.Breakdown.TotalPoints != 4 {
		t.Fatalf("one of a's two likes undone: %+v", d)
	}
	d.revoke(a2)
	if len(d.Tally.People) != 1 || d.Breakdown.TotalPoints != 2 || len(d.Tally.Items) != 1 {
		t.Fatalf("both of a's likes undone: %+v", d)
	}
}

// A day begun by the older server keeps its points, and an award of that time can still be taken back.
func TestTally_DayFromBeforeTheTally(t *testing.T) {
	d := DailyScore{Breakdown: ScoreBreakdown{PlansPoints: 25, PlansCount: 1, PostsPoints: 10, PostsCount: 5, TotalPoints: 35}}
	p, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "c", ActorUID: "a", ContentID: "p1", Kind: EventPostLike, At: established})
	d.award(p)
	if d.Breakdown.TotalPoints != 37 || !d.Tally.Partial {
		t.Fatalf("award on an older day: %+v", d)
	}
	d.revoke(LedgerEntry{ActorUID: "old", ContentID: "p0", Kind: EventPostLike, Delta: p.Delta})
	if d.Breakdown.TotalPoints != 35 || d.Breakdown.PostsPoints != 10 || d.Breakdown.PlansPoints != 25 {
		t.Fatalf("older award taken back: %+v", d.Breakdown)
	}
}

func TestTally_IsBounded(t *testing.T) {
	var d DailyScore
	for i := range 500 {
		n := 1
		if i == 0 {
			n = 5
		}
		for j := range n {
			p, _ := ScoreDeltaFor(EngagementInput{CreatorUID: "c", ActorUID: fmt.Sprintf("a%d_%d", i, j), ContentID: fmt.Sprintf("p%d", i), Kind: EventPostLike, At: established})
			d.award(p)
		}
	}
	if len(d.Tally.Items) != maxTallyItems || len(d.Tally.People) != maxTallyPeople {
		t.Fatalf("items %d people %d", len(d.Tally.Items), len(d.Tally.People))
	}
	if d.Breakdown.TotalPoints != 14 {
		t.Fatalf("total = %d, want 14: the best post is never dropped", d.Breakdown.TotalPoints)
	}
}

// Who read, watched or saved is not the creator's to export.
func TestDailyScore_ExportHasNoTally(t *testing.T) {
	d := DailyScore{UID: "c", Tally: Tally{People: map[string]int64{"secret-reader": 1}}}
	b, err := json.Marshal(d)
	if err != nil || strings.Contains(string(b), "secret-reader") || strings.Contains(string(b), "Tally") {
		t.Fatalf("export = %s, %v", b, err)
	}
}

func TestRollup_APlaceNeedsTenPeople(t *testing.T) {
	svc, repo := scoringSvc(t)
	svc.minPeople = MinPeopleForRank
	at := svc.now()
	fans := map[string]int{"few": 9, "ten": 10, "eleven": 11, "twelve": 12}
	for uid, n := range fans {
		repo.profiles[uid] = optedIn(uid, "in.hyd", "IN-TG")
		for f := range n {
			// Half of them the day before: the people of all the days are counted together.
			give(t, svc, uid, fmt.Sprintf("f%d", f), "p-"+uid, EventPostLike, at.AddDate(0, 0, -f%2))
		}
	}
	// More points than anyone, from 9 people.
	for f := range 9 {
		give(t, svc, "few", fmt.Sprintf("f%d", f), "b-few", EventPlanCheckIn, at)
	}
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	board := hydWeek(repo)
	if len(board.Entries) != 3 || board.ScoredCreators != 3 || board.Entries[0].UID != "twelve" {
		t.Fatalf("board = %+v, want twelve, eleven, ten", board)
	}
	view, err := svc.GetLeaderboard(context.Background(), "few", ScopeCity, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if view.Viewer.Rank != 0 || view.Viewer.TotalPoints != 243 || view.Viewer.PointsToTop10 != 0 || view.Viewer.PointsToNext != 0 {
		t.Fatalf("nine people: %+v, want their points and no place", view.Viewer)
	}
}

func TestRollup_DaysFromBeforeTheTallyStillRank(t *testing.T) {
	svc, repo := scoringSvc(t)
	svc.minPeople = MinPeopleForRank
	day := ISTDay(svc.now())
	for i := range 3 {
		uid := fmt.Sprintf("c%d", i)
		repo.profiles[uid] = optedIn(uid, "in.hyd", "IN-TG")
		repo.daily[uid+"_"+day] = DailyScore{UID: uid, Day: day, Breakdown: ScoreBreakdown{PostsPoints: 10, TotalPoints: 10}}
	}
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	if n := len(hydWeek(repo).Entries); n != 3 {
		t.Fatalf("entries = %d, want 3", n)
	}
}

// A day keeps the names of a limited number of people. When the kept ones have all taken their like back, the rest of the
// day's points are still known by post, so they go with the post; they are not the points of a day from before the tally.
func TestTally_AllPointsGoWithTheirPost(t *testing.T) {
	var d DailyScore
	give := func(i int) (RecordEventParams, LedgerEntry) {
		p := RecordEventParams{ActorUID: fmt.Sprintf("fan-%03d", i), ContentID: "p1", Kind: EventPostLike,
			Delta: ScoreBreakdown{PostsPoints: 2, TotalPoints: 2, PostsCount: 1}}
		return p, LedgerEntry{ActorUID: p.ActorUID, ContentID: p.ContentID, Kind: p.Kind, Delta: p.Delta}
	}
	const people = maxTallyPeople + 10
	for i := range people {
		p, _ := give(i)
		d.award(p)
	}
	for i := range people {
		_, le := give(i)
		d.revoke(le)
	}
	if d.Breakdown != (ScoreBreakdown{}) || d.Tally.Before != nil {
		t.Fatalf("points left after every like was taken back: %+v, before = %+v", d.Breakdown, d.Tally.Before)
	}
}
