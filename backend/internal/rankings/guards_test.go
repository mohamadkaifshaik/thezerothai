package rankings

import (
	"context"
	"errors"
	"testing"
	"time"

	"connectrpc.com/connect"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/internal/location"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func newGuardTestService(t *testing.T, repo *memRepo, loc *fakeLocationReader) *Service {
	t.Helper()
	cat, err := location.DefaultCatalog()
	if err != nil {
		t.Fatal(err)
	}
	if loc == nil {
		loc = &fakeLocationReader{}
	}
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	return NewService(Deps{
		Repo:     repo,
		Geo:      NewGeoResolver(cat),
		Location: loc,
		Directory: &fakeDirectory{profiles: map[string]identity.Profile{
			"u1": {UserID: "u1", Handle: "one", Status: identity.AccountStatusActive, CreatedAt: established},
			"u2": {UserID: "u2", Handle: "two", Status: identity.AccountStatusActive, CreatedAt: established},
			"u3": {UserID: "u3", Handle: "three", Status: identity.AccountStatusActive, CreatedAt: established},
		}},
		Flags: &fakeFlags{},
		Now:   func() time.Time { return now },
		// Most tests rank one or two creators; the publish threshold has its own test.
		MinCreatorsPerBoard: 1,
	})
}

func apiCode(t *testing.T, err error) connect.Code {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("want *apierr.Error, got %v", err)
	}
	return ae.Code
}

func optedIn(uid, city, state string) RankingProfile {
	return RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: state, DistrictCode: city}
}

func TestGetLeaderboard_RejectsUnknownGeo(t *testing.T) {
	cases := []struct {
		name  string
		scope Scope
		geo   string
	}{
		{"unknown city", ScopeDistrict, "in.nowhere"},
		{"state code as city", ScopeDistrict, "IN-TG"},
		{"unknown state", ScopeState, "IN-XX"},
		{"city as state", ScopeState, "in.hyd"},
		{"other country", ScopeCountry, "US"},
		{"injection-shaped key", ScopeDistrict, "in.hyd_week_all"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			repo := newMemRepo()
			svc := newGuardTestService(t, repo, nil)
			_, err := svc.GetLeaderboard(context.Background(), "u1", tc.scope, tc.geo, WindowWeek, CategoryAll)
			if err == nil {
				t.Fatal("want INVALID_ARGUMENT, got nil")
			}
			if c := apiCode(t, err); c != connect.CodeInvalidArgument {
				t.Fatalf("code = %v, want InvalidArgument", c)
			}
			if repo.snapshotReads != 0 {
				t.Fatalf("an invalid geo_code must not reach Firestore; snapshot reads = %d", repo.snapshotReads)
			}
		})
	}
}

func TestGetLeaderboard_CanonicalisesGeo(t *testing.T) {
	cases := []struct {
		scope     Scope
		geo, want string
		label     string
	}{
		{ScopeState, "in-tg", "IN-TG", "Telangana"},
		{ScopeCountry, "in", "IN", "India"},
		{ScopeDistrict, "IN.HYD", "in.hyd", "Hyderabad"},
		{ScopeDistrict, "in.hyd.gachibowli", "in.hyd", "Hyderabad"}, // an AREA folds into its city
	}
	for _, tc := range cases {
		svc := newGuardTestService(t, newMemRepo(), nil)
		lb, err := svc.GetLeaderboard(context.Background(), "u1", tc.scope, tc.geo, WindowWeek, CategoryAll)
		if err != nil {
			t.Fatalf("%s %q: %v", tc.scope, tc.geo, err)
		}
		if lb.GeoCode != tc.want || lb.RegionLabel != tc.label {
			t.Fatalf("%s %q: got (%q, %q), want (%q, %q)", tc.scope, tc.geo, lb.GeoCode, lb.RegionLabel, tc.want, tc.label)
		}
	}
}

func TestGetLeaderboard_NoRegionNeverGuessesHyderabad(t *testing.T) {
	repo := newMemRepo()
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()

	lb, err := svc.GetLeaderboard(ctx, "u1", ScopeCountry, "", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if lb.GeoCode != "IN" {
		t.Fatalf("country default = %q, want IN", lb.GeoCode)
	}

	for _, scope := range []Scope{ScopeDistrict, ScopeState} {
		repo.snapshotReads = 0
		lb, err := svc.GetLeaderboard(ctx, "u1", scope, "", WindowWeek, CategoryAll)
		if err != nil {
			t.Fatal(err)
		}
		if lb.GeoCode != "" || lb.RegionLabel != "" || len(lb.Entries) != 0 {
			t.Fatalf("%s with no region: got geo %q label %q entries %d, want an empty board", scope, lb.GeoCode, lb.RegionLabel, len(lb.Entries))
		}
		if repo.snapshotReads != 0 {
			t.Fatalf("%s with no region read a snapshot", scope)
		}
	}
}

func TestLeaderboards_HideWithdrawnAndMovedCreators(t *testing.T) {
	repo := newMemRepo()
	repo.profiles["u1"] = optedIn("u1", "in.hyd", "IN-TG")
	// u2 withdrew (no profile); u3 moved to Bengaluru after the last rollup.
	repo.profiles["u3"] = optedIn("u3", "in.blr", "IN-KA")
	key := BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	repo.snapshots[key] = BoardSnapshot{
		BoardKey: key, Scope: ScopeDistrict, GeoCode: "in.hyd", Window: WindowWeek, Category: CategoryAll,
		Entries: []SnapshotEntry{
			{Rank: 1, UID: "u2", TotalPoints: 90},
			{Rank: 2, UID: "u1", TotalPoints: 50},
			{Rank: 3, UID: "u3", TotalPoints: 40},
		},
	}
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()

	lb, err := svc.GetLeaderboard(ctx, "u1", ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if len(lb.Entries) != 1 || lb.Entries[0].UID != "u1" {
		t.Fatalf("authenticated board entries = %+v, want only u1", lb.Entries)
	}

	pub, err := svc.GetPublicLeaderboard(ctx, ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if len(pub.Entries) != 1 || pub.Entries[0].Handle != "one" {
		t.Fatalf("public board entries = %+v, want only @one", pub.Entries)
	}

	// The filtered board is cached: the second read above did not re-read profiles.
	if repo.profileBatchReads != 1 {
		t.Fatalf("profile batch reads = %d, want 1 (filtered snapshot cached)", repo.profileBatchReads)
	}
}

func TestGetCreatorBreakdown_RequiresOptIn(t *testing.T) {
	repo := newMemRepo()
	repo.profiles["u1"] = optedIn("u1", "in.hyd", "IN-TG")
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()

	if _, err := svc.GetCreatorBreakdown(ctx, "u1", "u2", WindowWeek); err == nil || apiCode(t, err) != connect.CodeNotFound {
		t.Fatalf("non-opted creator: err = %v, want NotFound", err)
	}
	if _, err := svc.GetCreatorBreakdown(ctx, "u2", "u2", WindowWeek); err != nil {
		t.Fatalf("own breakdown while not opted in: %v", err)
	}
	v, err := svc.GetCreatorBreakdown(ctx, "u2", "u1", WindowWeek)
	if err != nil {
		t.Fatalf("opted-in creator: %v", err)
	}
	if v.Profile == nil || v.Profile.UserID != "u1" {
		t.Fatalf("unexpected breakdown view: %+v", v)
	}
}
