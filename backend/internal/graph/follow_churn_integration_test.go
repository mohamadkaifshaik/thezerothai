//go:build integration

// follow_churn_integration_test.go: emulator tests of the Creator Studio follower stats under follow / unfollow churn
// (follow_churn.go): a same-day toggle nets to nothing, an older follow is a real loss, a pair that toggles too often is
// refused for the rest of the IST day, and none of it touches another pair.
package graph_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// wireStats turns on the creator stats writes of w's graph repo and returns today's stats reader for a creator.
func wireStats(t *testing.T, w wired) func(uid string) identity.DailyStats {
	t.Helper()
	stats := identity.NewDailyStatsRepo(w.client, func() bool { return false })
	w.graph.repo.SetStats(stats)
	return func(uid string) identity.DailyStats {
		t.Helper()
		day := identity.StatsDay(time.Now())
		got, err := stats.ReadDailyStats(context.Background(), uid, []string{day})
		if err != nil {
			t.Fatalf("ReadDailyStats(%s): %v", uid, err)
		}
		if len(got) != 1 {
			t.Fatalf("ReadDailyStats(%s) = %d days, want 1", uid, len(got))
		}
		return got[0]
	}
}

func idemKey(i int) string { return fmt.Sprintf("churn-key-%010d", i) }

// The report: one account pressing Follow / Unfollow on @disha over and over must not read as many new followers.
func TestFollowChurn_Integration_SameDayToggleNetsToNothing(t *testing.T) {
	w := newWired(t)
	statsOf := wireStats(t, w)
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	ctx := context.Background()

	k := 0
	next := func() string { k++; return idemKey(k) }
	for i := 0; i < 4; i++ { // under the churn cap
		if _, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("Follow #%d: %v", i, err)
		}
		if _, err := w.graph.Unfollow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("Unfollow #%d: %v", i, err)
		}
	}
	if _, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b"); err != nil {
		t.Fatalf("final Follow: %v", err)
	}

	got := statsOf("uid-b")
	if got.FollowersGained != 1 || got.FollowersLost != 0 {
		t.Fatalf("stats after 5 follows and 4 unfollows = gained %d, lost %d; want gained 1, lost 0",
			got.FollowersGained, got.FollowersLost)
	}
	me, err := w.identity.GetMe(ctx, "uid-b")
	if err != nil {
		t.Fatalf("GetMe: %v", err)
	}
	if me.Profile.FollowersCount != 1 {
		t.Errorf("FollowersCount = %d, want 1", me.Profile.FollowersCount)
	}

	if _, err := w.graph.Unfollow(ctx, "uid-a", next(), "uid-b"); err != nil {
		t.Fatalf("last Unfollow: %v", err)
	}
	got = statsOf("uid-b")
	if got.FollowersGained != 0 || got.FollowersLost != 0 {
		t.Fatalf("stats after the last unfollow = gained %d, lost %d; want 0, 0", got.FollowersGained, got.FollowersLost)
	}
}

// A follow from an earlier day is a real follower: unfollowing it today is a loss and leaves its gain on its own day.
func TestFollowChurn_Integration_OlderFollowIsALoss(t *testing.T) {
	w := newWired(t)
	statsOf := wireStats(t, w)
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	ctx := context.Background()

	if _, err := w.graph.Follow(ctx, "uid-a", idemKey(1), "uid-b"); err != nil {
		t.Fatalf("Follow: %v", err)
	}
	// Age the edge by three days.
	edge := w.client.Collection("follows").Doc("uid-a_uid-b")
	if _, err := edge.Update(ctx, []firestore.Update{{Path: "createdAt", Value: time.Now().Add(-72 * time.Hour)}}); err != nil {
		t.Fatalf("age the edge: %v", err)
	}
	if _, err := w.graph.Unfollow(ctx, "uid-a", idemKey(2), "uid-b"); err != nil {
		t.Fatalf("Unfollow: %v", err)
	}

	got := statsOf("uid-b")
	// Today's gain from the follow call stays (the edge's own day is faked); the exit is a loss, not a take-back.
	if got.FollowersGained != 1 || got.FollowersLost != 1 {
		t.Fatalf("stats = gained %d, lost %d; want gained 1, lost 1", got.FollowersGained, got.FollowersLost)
	}
}

// A block removes the follow too: the same net rule applies to the account that lost the follower.
func TestFollowChurn_Integration_BlockOfSameDayFollowerNetsToNothing(t *testing.T) {
	w := newWired(t)
	statsOf := wireStats(t, w)
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	ctx := context.Background()

	if _, err := w.graph.Follow(ctx, "uid-a", idemKey(1), "uid-b"); err != nil {
		t.Fatalf("Follow: %v", err)
	}
	if _, err := w.graph.Block(ctx, "uid-a", idemKey(2), "uid-b"); err != nil {
		t.Fatalf("Block: %v", err)
	}
	got := statsOf("uid-b")
	if got.FollowersGained != 0 || got.FollowersLost != 0 {
		t.Fatalf("stats = gained %d, lost %d; want 0, 0", got.FollowersGained, got.FollowersLost)
	}
}

// The sixth exit of a pair in one IST day is the last: the next Follow is refused with LIMIT_REACHED follow_churn, a
// replay is not, and a different pair is untouched.
func TestFollowChurn_Integration_CapRefusesFurtherFollows(t *testing.T) {
	w := newWired(t)
	statsOf := wireStats(t, w)
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	mustCreateProfile(t, w.identity, "uid-c", "userc")
	ctx := context.Background()

	k := 0
	next := func() string { k++; return idemKey(k) }
	for i := 0; i < 5; i++ {
		if _, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("Follow #%d: %v", i, err)
		}
		if _, err := w.graph.Unfollow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("Unfollow #%d: %v", i, err)
		}
	}

	_, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b")
	requireAPIError(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "limit", "follow_churn")

	if _, err := w.graph.Follow(ctx, "uid-a", next(), "uid-c"); err != nil {
		t.Fatalf("Follow of another account after the cap: %v", err)
	}
	if got := statsOf("uid-b"); got.FollowersGained != 0 || got.FollowersLost != 0 {
		t.Errorf("refused follow changed the stats: gained %d, lost %d", got.FollowersGained, got.FollowersLost)
	}
	me, err := w.identity.GetMe(ctx, "uid-b")
	if err != nil {
		t.Fatalf("GetMe: %v", err)
	}
	if me.Profile.FollowersCount != 0 {
		t.Errorf("FollowersCount = %d, want 0 (the follow was refused)", me.Profile.FollowersCount)
	}
}

// A withdrawn follow request counts toward the cap too: request, withdraw, request is the same churn.
func TestFollowChurn_Integration_WithdrawnRequestsCountTowardTheCap(t *testing.T) {
	w := newWired(t)
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	protect(t, w, "uid-b")
	ctx := context.Background()

	k := 0
	next := func() string { k++; return idemKey(k) }
	for i := 0; i < 5; i++ {
		if _, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("request #%d: %v", i, err)
		}
		if _, err := w.graph.Unfollow(ctx, "uid-a", next(), "uid-b"); err != nil {
			t.Fatalf("withdraw #%d: %v", i, err)
		}
	}
	_, err := w.graph.Follow(ctx, "uid-a", next(), "uid-b")
	requireAPIError(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, "limit", "follow_churn")
}

// churnDocs counts the followChurn docs whose field equals uid.
func churnDocs(t *testing.T, w wired, field, uid string) int {
	t.Helper()
	snaps, err := w.client.Collection("followChurn").Where(field, "==", uid).Documents(context.Background()).GetAll()
	if err != nil {
		t.Fatalf("query followChurn: %v", err)
	}
	return len(snaps)
}

// Right to delete: the follow_requests step removes the churn counters of the deleted account on both sides (as the
// follower and as the followee), including more than one batch of them, and leaves other pairs' counters alone.
func TestFollowChurn_Integration_AccountDeletionErasesCounters(t *testing.T) {
	w := newWired(t)
	mustCreateProfile(t, w.identity, "uid-u", "useru")
	mustCreateProfile(t, w.identity, "uid-a", "usera")
	mustCreateProfile(t, w.identity, "uid-b", "userb")
	mustCreateProfile(t, w.identity, "uid-c", "userc")
	ctx := context.Background()

	k := 0
	next := func() string { k++; return idemKey(k) }
	// u unfollows b (u is the follower), a unfollows u (u is the followee), a unfollows c (a pair u is not in).
	for _, p := range [][2]string{{"uid-u", "uid-b"}, {"uid-a", "uid-u"}, {"uid-a", "uid-c"}} {
		if _, err := w.graph.Follow(ctx, p[0], next(), p[1]); err != nil {
			t.Fatalf("Follow %v: %v", p, err)
		}
		if _, err := w.graph.Unfollow(ctx, p[0], next(), p[1]); err != nil {
			t.Fatalf("Unfollow %v: %v", p, err)
		}
	}
	// More than one page of the account's own counters (other days of the same pairs).
	for lo := 0; lo < 520; lo += 260 {
		b := w.client.Batch()
		for i := lo; i < lo+260; i++ {
			id := fmt.Sprintf("uid-u_uid-x%d_2026010%d", i, i%9)
			b.Set(w.client.Collection("followChurn").Doc(id), map[string]any{"followerId": "uid-u", "followeeId": fmt.Sprintf("uid-x%d", i), "n": 1})
		}
		if _, err := b.Commit(ctx); err != nil {
			t.Fatalf("seed counters: %v", err)
		}
	}
	if got := churnDocs(t, w, "followerId", "uid-u"); got != 521 {
		t.Fatalf("seeded follower-side counters = %d, want 521", got)
	}

	e := graph.NewRequestEraser(w.graph.repo)
	cp, done := graph.RequestCheckpoint{}, false
	for calls := 0; !done; calls++ {
		var err error
		if cp, done, err = e.PurgeUser(ctx, "uid-u", cp); err != nil {
			t.Fatalf("PurgeUser call %d: %v", calls, err)
		}
		if calls > 20 {
			t.Fatal("the step did not finish")
		}
	}
	if n := churnDocs(t, w, "followerId", "uid-u") + churnDocs(t, w, "followeeId", "uid-u"); n != 0 {
		t.Errorf("%d churn docs naming uid-u remain", n)
	}
	if n := churnDocs(t, w, "followerId", "uid-a"); n != 1 {
		t.Errorf("uid-a's counter for uid-c = %d docs, want 1 (another pair must stay)", n)
	}
}
