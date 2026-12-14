package rankings

import (
	"context"
	"errors"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

type errDirectory struct {
	fakeDirectory
	err error
}

func (d *errDirectory) GetProfiles(_ context.Context, uids []string) (map[string]identity.Profile, error) {
	if d.err != nil {
		return nil, d.err
	}
	out := make(map[string]identity.Profile, len(uids))
	for _, uid := range uids {
		if p, ok := d.profiles[uid]; ok {
			out[uid] = p
		}
	}
	return out, nil
}

func TestGetLeaderboard_FailsClosedAndSkipsMissingProfiles(t *testing.T) {
	repo := newMemRepo()
	dir := &errDirectory{
		fakeDirectory: fakeDirectory{profiles: map[string]identity.Profile{
			"u1": {UserID: "u1", Handle: "one", Status: identity.AccountStatusActive, CreatedAt: established},
			// u2 intentionally absent (deleted/erased)
		}},
	}
	svc := newGuardTestService(t, repo, nil)
	svc.directory = dir
	ctx := context.Background()

	// Seed a board with u1 (active) and u2 (missing from directory).
	boardKey := BoardKey(ScopeCountry, DefaultCountryCode, WindowWeek, CategoryAll)
	repo.profiles["u1"] = RankingProfile{UID: "u1", OptedIn: true, CountryCode: DefaultCountryCode, StateCode: "IN-TG", DistrictCode: "in.hyd"}
	repo.profiles["u2"] = RankingProfile{UID: "u2", OptedIn: true, CountryCode: DefaultCountryCode, StateCode: "IN-TG", DistrictCode: "in.hyd"}
	repo.snapshots[boardKey] = BoardSnapshot{
		BoardKey: boardKey,
		Scope:    ScopeCountry,
		GeoCode:  DefaultCountryCode,
		Window:   WindowWeek,
		Category: CategoryAll,
		Entries: []SnapshotEntry{
			{Rank: 1, UID: "u1", TotalPoints: 100},
			{Rank: 2, UID: "u2", TotalPoints: 80},
		},
	}

	// Missing profile (u2) must be skipped, not rendered with nil Profile / raw UID.
	lb, err := svc.GetLeaderboard(ctx, "viewer", ScopeCountry, DefaultCountryCode, WindowWeek, CategoryAll)
	if err != nil {
		t.Fatalf("GetLeaderboard: %v", err)
	}
	if len(lb.Entries) != 1 || lb.Entries[0].UID != "u1" {
		t.Fatalf("entries = %+v, want only u1 (u2 has nil profile)", lb.Entries)
	}

	// Directory outage must fail closed (return error).
	dir.err = errors.New("directory unavailable")
	if _, err := svc.GetLeaderboard(ctx, "viewer", ScopeCountry, DefaultCountryCode, WindowWeek, CategoryAll); err == nil {
		t.Fatal("expected error on directory outage, got nil")
	}
}
