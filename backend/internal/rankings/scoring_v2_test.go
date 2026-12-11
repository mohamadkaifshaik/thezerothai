package rankings

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

func scoringSvc(t *testing.T) (*Service, *memRepo) {
	t.Helper()
	repo := newMemRepo()
	svc := newGuardTestService(t, repo, nil)
	if _, err := svc.SetRankingRegion(context.Background(), "u1", "in.hyd", "idem-key-000000000001"); err != nil {
		t.Fatal(err)
	}
	return svc, repo
}

func dayTotal(repo *memRepo, uid string, at time.Time) int64 {
	return repo.daily[fmt.Sprintf("%s_%s", uid, ISTDay(at))].Breakdown.TotalPoints
}

func TestScoring_OnlyOptedInCreatorsAccumulate(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u2", ActorUID: "fan", ContentID: "p1", Kind: EventPostLike, At: at})
	if len(repo.events) != 0 || len(repo.daily) != 0 {
		t.Fatalf("a creator who never opted in got writes: events=%d daily=%d", len(repo.events), len(repo.daily))
	}
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p1", Kind: EventPostLike, At: at})
	if got := dayTotal(repo, "u1", at); got != PointsPostLike {
		t.Fatalf("opted-in creator total = %d, want %d", got, PointsPostLike)
	}
}

func TestScoring_PairCapPerActorPerCreatorPerDay(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	// One fan comments on 10 posts: 3 pts each, capped at 20 for the day (6 comments = 18, the 7th would be 21).
	for i := 0; i < 10; i++ {
		_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: fmt.Sprintf("p%d", i), Kind: EventPostComment, At: at})
	}
	if got := dayTotal(repo, "u1", at); got != 18 {
		t.Fatalf("one fan's day = %d, want 18 (cap %d)", got, MaxPointsPerActorPerCreatorPerDay)
	}
	// A like (2 pts) still fits under the cap; the next does not.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p0", Kind: EventPostLike, At: at})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p1", Kind: EventPostLike, At: at})
	if got := dayTotal(repo, "u1", at); got != 20 {
		t.Fatalf("after likes = %d, want 20", got)
	}
	// Another fan is not affected, and the cap resets the next IST day.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan2", ContentID: "p1", Kind: EventPostLike, At: at})
	next := at.Add(24 * time.Hour)
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p2", Kind: EventPostLike, At: next})
	if dayTotal(repo, "u1", at) != 22 || dayTotal(repo, "u1", next) != PointsPostLike {
		t.Fatalf("other fan / next day not scored: today=%d tomorrow=%d", dayTotal(repo, "u1", at), dayTotal(repo, "u1", next))
	}
}

func TestScoring_OrganiserPlanCapPerDay(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	// Five plans in one day, one attendee each: only the first 3 plans score.
	for i := 0; i < 5; i++ {
		_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: fmt.Sprintf("att%d", i), ContentID: fmt.Sprintf("b%d", i), Kind: EventPlanCheckIn, At: at})
	}
	if got := dayTotal(repo, "u1", at); got != 3*PointsPlanCheckIn {
		t.Fatalf("plans day = %d, want %d", got, 3*PointsPlanCheckIn)
	}
	// More attendees of an already-scored plan still count.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "att9", ContentID: "b0", Kind: EventPlanCheckIn, At: at})
	if got := dayTotal(repo, "u1", at); got != 4*PointsPlanCheckIn {
		t.Fatalf("second attendee of a scored plan = %d, want %d", got, 4*PointsPlanCheckIn)
	}
}

func TestScoring_ActorEligibility(t *testing.T) {
	repo := newMemRepo()
	svc := newGuardTestService(t, repo, nil)
	now := svc.now()
	svc.directory = &fakeDirectory{strict: true, profiles: map[string]identity.Profile{
		"old":       {UserID: "old", Status: identity.AccountStatusActive, CreatedAt: now.Add(-8 * 24 * time.Hour)},
		"fresh":     {UserID: "fresh", Status: identity.AccountStatusActive, CreatedAt: now.Add(-2 * 24 * time.Hour)},
		"suspended": {UserID: "suspended", Status: identity.AccountStatusSuspended, CreatedAt: established},
	}}
	ctx := context.Background()
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.hyd", "idem-key-000000000001"); err != nil {
		t.Fatal(err)
	}
	for _, a := range []string{"old", "fresh", "suspended", "ghost"} {
		_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: a, ContentID: "p-" + a, Kind: EventPostLike, At: now})
	}
	if got := dayTotal(repo, "u1", now); got != PointsPostLike {
		t.Fatalf("total = %d, want only the established active actor's %d", got, PointsPostLike)
	}
}

func TestScoring_RevocationAndReScore(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	like := EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p1", Kind: EventPostLike, At: at}
	_ = svc.RecordEngagement(ctx, like)
	_ = svc.RevokeEngagement(ctx, RevokeInput{ActorUID: "fan", ContentID: "p1", Action: "like"})
	if got := dayTotal(repo, "u1", at); got != 0 {
		t.Fatalf("after unlike = %d, want 0", got)
	}
	// Unliking twice takes nothing more; liking again scores again.
	_ = svc.RevokeEngagement(ctx, RevokeInput{ActorUID: "fan", ContentID: "p1", Action: "like"})
	_ = svc.RecordEngagement(ctx, like)
	if got := dayTotal(repo, "u1", at); got != PointsPostLike {
		t.Fatalf("after re-like = %d, want %d", got, PointsPostLike)
	}
	// Like/unlike loops burn the pair cap instead of farming points.
	for i := 0; i < 20; i++ {
		_ = svc.RevokeEngagement(ctx, RevokeInput{ActorUID: "fan", ContentID: "p1", Action: "like"})
		_ = svc.RecordEngagement(ctx, like)
	}
	if got := dayTotal(repo, "u1", at); got > PointsPostLike {
		t.Fatalf("like/unlike loop = %d, want at most %d", got, PointsPostLike)
	}
}

func TestScoring_UnbookmarkKeepsReadPoints(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	// The read-time dwell scores the article; the later bookmark dedupes under the same key.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "a1", Kind: EventArticleDwell, At: at})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "a1", Kind: EventArticleBookmark, At: at})
	_ = svc.RevokeEngagement(ctx, RevokeInput{ActorUID: "fan", ContentID: "a1", Action: "bookmark"})
	if got := dayTotal(repo, "u1", at); got != PointsArticleEngage {
		t.Fatalf("after unbookmark = %d, want the dwell's %d kept", got, PointsArticleEngage)
	}
	// A bookmark-only article award is revoked by the unbookmark.
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan2", ContentID: "a1", Kind: EventArticleBookmark, At: at})
	_ = svc.RevokeEngagement(ctx, RevokeInput{ActorUID: "fan2", ContentID: "a1", Action: "bookmark"})
	if got := dayTotal(repo, "u1", at); got != PointsArticleEngage {
		t.Fatalf("after second unbookmark = %d, want %d", got, PointsArticleEngage)
	}
}

func TestScoring_DeletedPostRevokesItsAwards(t *testing.T) {
	svc, repo := scoringSvc(t)
	ctx := context.Background()
	at := svc.now()
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan", ContentID: "p1", Kind: EventPostLike, At: at})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan2", ContentID: "p1", Kind: EventPostComment, SourceID: "r1", At: at})
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan3", ContentID: "p2", Kind: EventPostComment, SourceID: "r2", At: at})
	// The commenter deletes their reply: only that comment's points go.
	_ = svc.RevokeContent(ctx, "r2")
	if got := dayTotal(repo, "u1", at); got != PointsPostLike+PointsPostComment {
		t.Fatalf("after reply delete = %d", got)
	}
	// The creator deletes p1: its like and its comment go.
	_ = svc.RevokeContent(ctx, "p1")
	if got := dayTotal(repo, "u1", at); got != 0 {
		t.Fatalf("after post delete = %d, want 0", got)
	}
}

func TestScoreBreakdownSubNeverNegative(t *testing.T) {
	b := ScoreBreakdown{PostsPoints: 2, TotalPoints: 2}
	b.Sub(ScoreBreakdown{PostsPoints: 5, TotalPoints: 5, VideosPoints: 1})
	if b != (ScoreBreakdown{}) {
		t.Fatalf("Sub = %+v, want zero", b)
	}
}
