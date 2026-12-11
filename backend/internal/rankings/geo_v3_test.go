package rankings

import (
	"context"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/location"
)

func TestGeoResolver_StatesComeFromTheCatalogue(t *testing.T) {
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	geo := NewGeoResolver(cat)
	for id, want := range map[string]GeoHierarchy{
		"in.ncr.gurugram":   {DistrictCode: "in.gurugram", StateCode: "IN-HR", StateName: "Haryana"},
		"in.gurugram":       {DistrictCode: "in.gurugram", StateCode: "IN-HR", StateName: "Haryana"},
		"in.ncr.noida":      {DistrictCode: "in.noida", StateCode: "IN-UP", StateName: "Uttar Pradesh"},
		"in.newdelhi":       {DistrictCode: "in.ncr", StateCode: "IN-DL", StateName: "Delhi"},
		"in.ncr.saket":      {DistrictCode: "in.ncr", StateCode: "IN-DL", StateName: "Delhi"},
		"in.hyd.gachibowli": {DistrictCode: "in.hyd", StateCode: "IN-TG", StateName: "Telangana"},
	} {
		h, err := geo.ResolveArea(id)
		if err != nil {
			t.Fatalf("ResolveArea(%s): %v", id, err)
		}
		if h.DistrictCode != want.DistrictCode || h.StateCode != want.StateCode || h.StateName != want.StateName || h.CountryCode != "IN" {
			t.Errorf("ResolveArea(%s) = %+v, want city %s state %s (%s)", id, h, want.DistrictCode, want.StateCode, want.StateName)
		}
	}
	// Retired ids resolve (stored profiles re-bucket) but can never be picked.
	for _, id := range []string{"in.ncr.gurugram", "in.ncr.noida", "in.newdelhi"} {
		if geo.Pickable(id) {
			t.Errorf("%s is retired and must not be pickable", id)
		}
	}
	if lbl, ok := geo.LabelFor(ScopeState, "in-hr"); !ok || lbl != "Haryana" {
		t.Errorf("LabelFor(state, in-hr) = %q, %v", lbl, ok)
	}
	if lbl, ok := geo.LabelFor(ScopeDistrict, "in.ncr"); !ok || lbl != "Delhi" {
		t.Errorf("LabelFor(city, in.ncr) = %q, %v", lbl, ok)
	}
}

// A profile stored before catalogue v3 (Gurugram picked as a Delhi neighbourhood, codes saved as in.ncr / IN-DL) is
// re-bucketed on read and at rollup: it ranks on the Gurugram and Haryana boards, never on Delhi's.
func TestRollup_RebucketsProfilesFromTheCatalogue(t *testing.T) {
	repo := newMemRepo()
	repo.profiles["u1"] = RankingProfile{UID: "u1", OptedIn: true, AreaID: "in.ncr.gurugram",
		CountryCode: "IN", StateCode: "IN-DL", StateName: "Delhi", DistrictCode: "in.ncr", DistrictName: "Delhi NCR"}
	repo.profiles["u2"] = RankingProfile{UID: "u2", OptedIn: true, // pre-v3 profile without an area id, on a retired city
		CountryCode: "IN", StateCode: "IN-DL", DistrictCode: "in.newdelhi"}
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()
	at := svc.now()
	for _, c := range []string{"u1", "u2"} {
		if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: c, ActorUID: "u3", ContentID: "p-" + c, Kind: EventPostLike, At: at}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	board := func(scope Scope, geo string) []string {
		snap := repo.snapshots[BoardKey(scope, geo, WindowWeek, CategoryAll)]
		var uids []string
		for _, e := range snap.Entries {
			uids = append(uids, e.UID)
		}
		return uids
	}
	if got := board(ScopeDistrict, "in.gurugram"); len(got) != 1 || got[0] != "u1" {
		t.Errorf("Gurugram board = %v, want [u1]", got)
	}
	if got := board(ScopeState, "IN-HR"); len(got) != 1 || got[0] != "u1" {
		t.Errorf("Haryana board = %v, want [u1]", got)
	}
	if got := board(ScopeDistrict, "in.ncr"); len(got) != 1 || got[0] != "u2" {
		t.Errorf("Delhi board = %v, want [u2] (in.newdelhi folds into in.ncr)", got)
	}
	if got := board(ScopeDistrict, "in.newdelhi"); len(got) != 0 {
		t.Errorf("the retired in.newdelhi board must not be written, got %v", got)
	}

	lb, err := svc.GetLeaderboard(ctx, "u1", ScopeState, "", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if lb.GeoCode != "IN-HR" || lb.Viewer.RegionLabel != "Haryana" {
		t.Errorf("u1's own state board = %s (%s), want IN-HR (Haryana)", lb.GeoCode, lb.Viewer.RegionLabel)
	}
}
