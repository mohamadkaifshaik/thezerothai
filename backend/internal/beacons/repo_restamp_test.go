package beacons

import (
	"slices"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

// restampCatalogJSON is a later catalogue release: alpha gained gamma as a neighbour, and the old ward moved into a
// successor (moved, retired, successor gamma).
const restampCatalogJSON = `{"version": 2, "areas": [
{"id": "in.tst", "name": "Testpur", "kind": "CITY", "city": "in.tst", "state": "IN-KA", "aliases": [], "neighbours": [], "retired": false},
{"id": "in.tst.alpha", "name": "Alpha", "kind": "AREA", "city": "in.tst", "aliases": [], "neighbours": ["in.tst.beta", "in.tst.gamma"], "retired": false},
{"id": "in.tst.beta", "name": "Beta", "kind": "AREA", "city": "in.tst", "aliases": [], "neighbours": ["in.tst.alpha", "in.tst.gamma"], "retired": false},
{"id": "in.tst.gamma", "name": "Gamma", "kind": "AREA", "city": "in.tst", "aliases": [], "neighbours": ["in.tst.alpha", "in.tst.beta"], "retired": false},
{"id": "in.tst.moved", "name": "Moved", "kind": "AREA", "city": "in.tst", "aliases": [], "neighbours": [], "retired": true, "successor": "in.tst.gamma"},
{"id": "in.tst.old", "name": "Old Town", "kind": "AREA", "city": "in.tst", "aliases": [], "neighbours": [], "retired": true}
]}`

// TestRestampUpdates: a plan copied from an older catalogue is brought in step (new neighbours; a retired area moves to
// its successor); a plan already in step, one without an area and one whose area no longer resolves write nothing.
func TestRestampUpdates(t *testing.T) {
	cat, err := location.ParseCatalog([]byte(restampCatalogJSON))
	if err != nil {
		t.Fatal(err)
	}
	stamp := func(id string) []string {
		a, ok := cat.Resolve(id)
		if !ok {
			t.Fatalf("resolve %s", id)
		}
		return denormalise(a).NearAreaIDs
	}
	tests := []struct {
		name           string
		in             beaconDoc
		wantArea       string
		wantNear       []string
		wantWrite      bool
		wantUnresolved bool
	}{
		{"old neighbours", beaconDoc{AreaID: areaAlpha, CityID: areaCity, NearAreaIDs: []string{areaAlpha, areaBeta}}, areaAlpha, stamp(areaAlpha), true, false},
		{"retired with a successor", beaconDoc{AreaID: "in.tst.moved", CityID: areaCity, NearAreaIDs: []string{"in.tst.moved"}}, areaGamma, stamp(areaGamma), true, false},
		{"in step", beaconDoc{AreaID: areaBeta, CityID: areaCity, NearAreaIDs: stamp(areaBeta)}, areaBeta, stamp(areaBeta), false, false},
		{"no area", beaconDoc{}, "", nil, false, false},
		{"retired with no successor", beaconDoc{AreaID: areaRetired, CityID: areaCity, NearAreaIDs: []string{areaRetired}}, areaRetired, []string{areaRetired}, false, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			d := tt.in
			u, unresolved := restampUpdates(cat, &d)
			if (len(u) > 0) != tt.wantWrite || unresolved != tt.wantUnresolved {
				t.Fatalf("updates %v, unresolved %t", u, unresolved)
			}
			if d.AreaID != tt.wantArea || !slices.Equal(d.NearAreaIDs, tt.wantNear) || (d.AreaID != "" && d.CityID != areaCity) {
				t.Fatalf("doc after = %+v", d)
			}
			if tt.wantWrite && (u[0].Path != "areaId" || u[0].Value != tt.wantArea || !slices.Equal(u[2].Value.([]string), tt.wantNear)) {
				t.Fatalf("updates = %v", u)
			}
		})
	}
	if u, unresolved := restampUpdates(nil, &beaconDoc{AreaID: areaAlpha}); u != nil || unresolved {
		t.Fatal("a nil catalogue wrote")
	}
}
