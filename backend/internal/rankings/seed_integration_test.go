//go:build integration

package rankings

import (
	"context"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

// TestSeedLocalDemo runs what cmd/seedrankings runs, twice, as people do: every demo creator is stored, the rollup makes a ranking out of
// them, and the second run changes nothing.
func TestSeedLocalDemo(t *testing.T) {
	_, client := newIntegrationRepo(t)
	ctx := context.Background()
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	counts := func() (n [3]int) {
		for i, col := range []string{"users", colProfiles, colDaily} {
			docs, err := client.Collection(col).Documents(ctx).GetAll()
			if err != nil {
				t.Fatal(err)
			}
			n[i] = len(docs)
		}
		return n
	}
	for run := 1; run <= 2; run++ {
		if err := SeedLocalDemo(ctx, client, NewGeoResolver(cat)); err != nil {
			t.Fatalf("run %d: %v", run, err)
		}
		if got := counts(); got != [3]int{12, 12, 12} {
			t.Fatalf("run %d stored %v users, profiles and scores, want 12 of each", run, got)
		}
		if boards, err := client.Collection(colSnapshots).Documents(ctx).GetAll(); err != nil || len(boards) == 0 {
			t.Fatalf("run %d made %d ranking boards (%v)", run, len(boards), err)
		}
	}
}
