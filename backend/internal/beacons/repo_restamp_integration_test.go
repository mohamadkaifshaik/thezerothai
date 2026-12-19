//go:build integration

package beacons

import (
	"context"
	"slices"
	"testing"
	"time"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

// TestRepo_RestampAreas (location audit P2): live plans copied from an older catalogue are brought in step (new
// neighbours, a retired area moved to its successor) with updatedAt bumped; a dry run writes nothing; pages resume
// through the cursor; a second run finds nothing to do.
func TestRepo_RestampAreas(t *testing.T) {
	e := newRepoEnv(t)
	ctx := context.Background()
	cat, err := location.ParseCatalog([]byte(restampCatalogJSON))
	if err != nil {
		t.Fatal(err)
	}
	withArea := func(uid, key string, area AreaFields) string {
		b := e.beaconAt(uid, "", e.now.Add(time.Hour))
		b.Area = area
		return e.create(t, uid, key, b).Beacon.ID
	}
	stale := withArea("org-rs1", itKeyA, AreaFields{AreaID: areaAlpha, CityID: areaCity, NearAreaIDs: []string{areaAlpha, areaBeta}})
	moved := withArea("org-rs2", itKeyA, AreaFields{AreaID: "in.tst.moved", CityID: areaCity, NearAreaIDs: []string{"in.tst.moved"}})
	gone := withArea("org-rs3", itKeyA, AreaFields{AreaID: areaRetired, CityID: areaCity, NearAreaIDs: []string{areaRetired}})
	_ = withArea("org-rs4", itKeyA, AreaFields{})

	dry, err := e.repo.RestampAreas(ctx, cat, "", 10, true, e.now)
	if err != nil || dry.Scanned != 4 || dry.WithArea != 3 || dry.Restamped != 2 || dry.Unresolved != 1 || dry.Next != "" {
		t.Fatalf("dry run = %+v, %v", dry, err)
	}
	if got, _ := e.repo.Get(ctx, stale); !slices.Equal(got.Area.NearAreaIDs, []string{areaAlpha, areaBeta}) {
		t.Fatalf("dry run wrote: %+v", got.Area)
	}

	var total AreaRestampPage
	after := ""
	for range 10 {
		p, err := e.repo.RestampAreas(ctx, cat, after, 2, false, e.now.Add(time.Minute))
		if err != nil {
			t.Fatal(err)
		}
		total.Scanned += p.Scanned
		total.Restamped += p.Restamped
		total.Unresolved += p.Unresolved
		if after = p.Next; after == "" {
			break
		}
	}
	if total.Scanned != 4 || total.Restamped != 2 || total.Unresolved != 1 {
		t.Fatalf("paged run = %+v", total)
	}
	want := func(id string) AreaFields {
		a, _ := cat.Resolve(id)
		return denormalise(a)
	}
	if got, _ := e.repo.Get(ctx, stale); got.Area.AreaID != areaAlpha || !slices.Equal(got.Area.NearAreaIDs, want(areaAlpha).NearAreaIDs) ||
		!got.UpdatedAt.Equal(e.now.Add(time.Minute)) {
		t.Fatalf("stale plan after = %+v (updated %v)", got.Area, got.UpdatedAt)
	}
	if got, _ := e.repo.Get(ctx, moved); got.Area.AreaID != areaGamma || !slices.Equal(got.Area.NearAreaIDs, want(areaGamma).NearAreaIDs) {
		t.Fatalf("moved plan after = %+v", got.Area)
	}
	if got, _ := e.repo.Get(ctx, gone); got.Area.AreaID != areaRetired {
		t.Fatalf("unresolved plan changed: %+v", got.Area)
	}
	again, err := e.repo.RestampAreas(ctx, cat, "", 10, false, e.now.Add(2*time.Minute))
	if err != nil || again.Restamped != 0 || again.Unresolved != 1 {
		t.Fatalf("second run = %+v, %v", again, err)
	}
}
