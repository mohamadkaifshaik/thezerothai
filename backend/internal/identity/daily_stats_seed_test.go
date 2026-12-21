package identity

import (
	"testing"

	"cloud.google.com/go/firestore"
)

// A seed account's activity is staged on nobody's daily stats; everyone else's still is, and so are the post-keyed
// stages (views) on a seed account's own posts.
func TestStageDaily_ExcludedActors(t *testing.T) {
	r := NewDailyStatsRepo(&firestore.Client{}, nil).WithExcludedActors(map[string]struct{}{"seed1": {}})
	b := &statsBatch{}
	r.StageDaily(b, "creator", "20261115", "seed1", DailyDelta{Engagements: 1})
	if len(b.sets) != 0 {
		t.Fatalf("a seed account's like was staged: %+v", b.sets)
	}
	r.StageDaily(b, "creator", "20261115", "fan", DailyDelta{Engagements: 1})
	r.StageDaily(b, "seed1", "20261115", "1234567890123456789", DailyDelta{Impressions: 2})
	if len(b.sets) != 2 {
		t.Fatalf("sets = %d, want 2 (a real fan's like and the views on the seed account's post)", len(b.sets))
	}

	// No excluded actors: nothing changes.
	plain := NewDailyStatsRepo(&firestore.Client{}, nil).WithExcludedActors(nil)
	b = &statsBatch{}
	plain.StageDaily(b, "creator", "20261115", "seed1", DailyDelta{Engagements: 1})
	if len(b.sets) != 1 {
		t.Fatalf("sets = %d, want 1", len(b.sets))
	}
}

// ExcludesActor answers for the hot counter fold, which stages its stat later and without the actor.
func TestExcludesActor(t *testing.T) {
	r := NewDailyStatsRepo(&firestore.Client{}, nil).WithExcludedActors(map[string]struct{}{"seed1": {}})
	if !r.ExcludesActor("seed1") || r.ExcludesActor("fan") || r.ExcludesActor("") {
		t.Fatal("ExcludesActor: want seed1 only")
	}
	var none *DailyStatsRepo
	if none.ExcludesActor("seed1") || NewDailyStatsRepo(&firestore.Client{}, nil).ExcludesActor("seed1") {
		t.Fatal("a nil repo, or one with no excluded actors, excludes nobody")
	}
}
