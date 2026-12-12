//go:build integration

package identity_test

import (
	"context"
	"fmt"
	"math/rand"
	"sync"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
)

// TestDailyStatsRepo_HotCreatorConcurrentWrites (Phase B): 20 likes and 20 follows from different people land on one
// creator's day at the same time, each in its own batch as the real actions stage them. Every commit succeeds (no
// contention error reaches the caller) and the day reads back as exactly 20 engagements and 20 followers gained,
// whatever shards the keys fall on.
func TestDailyStatsRepo_HotCreatorConcurrentWrites(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	r := identity.NewDailyStatsRepo(client, nil)
	uid := fmt.Sprintf("stats-hot-%d", rand.Int63())
	const day, actors = "20261115", 20

	var wg sync.WaitGroup
	errs := make(chan error, 2*actors)
	start := make(chan struct{})
	for i := 0; i < actors; i++ {
		for _, d := range []identity.DailyDelta{{Engagements: 1}, {FollowersGained: 1}} {
			wg.Add(1)
			go func(key string, d identity.DailyDelta) {
				defer wg.Done()
				<-start
				b := store.NewFirestoreBatch(client)
				r.StageDaily(b, uid, day, key, d)
				if err := b.Commit(ctx); err != nil {
					errs <- fmt.Errorf("%s: %w", key, err)
				}
			}(fmt.Sprintf("actor-%d", i), d)
		}
	}
	close(start)
	wg.Wait()
	close(errs)
	for err := range errs {
		t.Errorf("commit failed under contention: %v", err)
	}

	got, err := r.ReadDailyStats(ctx, uid, []string{day})
	if err != nil {
		t.Fatal(err)
	}
	want := identity.DailyStats{Date: day, Engagements: actors, FollowersGained: actors}
	if len(got) != 1 || got[0] != want {
		t.Fatalf("day = %+v, want %+v", got, want)
	}
}

// TestDailyStatsRepo_DateFieldWinsOverID (Phase B): a shard doc whose id falls in the window but whose date field
// names another day is counted on that other day, so it never adds to the window's numbers.
func TestDailyStatsRepo_DateFieldWinsOverID(t *testing.T) {
	ctx := context.Background()
	client := newTestClient(t)
	r := identity.NewDailyStatsRepo(client, nil)
	uid := fmt.Sprintf("stats-date-%d", rand.Int63())
	col := client.Collection("users").Doc(uid).Collection(identity.DailyStatsSubcollection)
	if _, err := col.Doc("20261115_0").Set(ctx, map[string]any{"date": "20261115", "shard": 0, "impressions": 3}); err != nil {
		t.Fatal(err)
	}
	if _, err := col.Doc("20261115_1").Set(ctx, map[string]any{"date": "20261101", "shard": 1, "impressions": 500}); err != nil {
		t.Fatal(err)
	}
	got, err := r.ReadDailyStats(ctx, uid, []string{"20261115"})
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 1 || got[0].Impressions != 3 {
		t.Fatalf("day = %+v, want 3 impressions (the other day's doc ignored)", got)
	}
}
