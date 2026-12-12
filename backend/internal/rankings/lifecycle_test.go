package rankings

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestApplyRegionChange(t *testing.T) {
	t0 := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	hyd := RankingProfile{UID: "u", DistrictCode: "in.hyd", StateCode: "IN-TG", CountryCode: "IN"}
	blr := RankingProfile{UID: "u", DistrictCode: "in.blr", StateCode: "IN-KA", CountryCode: "IN"}

	first, err := ApplyRegionChange(nil, hyd, t0)
	if err != nil {
		t.Fatal(err)
	}
	if !first.OptedIn || first.RegionSince != "20261206" || !first.GeoCooldownUntil.Equal(t0.Add(GeoChangeCooldown)) || !first.GraceUntil.Equal(t0.Add(RegionChangeGrace)) {
		t.Fatalf("first opt-in = %+v", first)
	}

	// Same city again: everything carries over.
	again, err := ApplyRegionChange(&first, hyd, t0.Add(3*24*time.Hour))
	if err != nil || again.RegionSince != first.RegionSince || !again.GeoCooldownUntil.Equal(first.GeoCooldownUntil) || !again.GraceUntil.Equal(first.GraceUntil) {
		t.Fatalf("same-city re-save = %+v, %v", again, err)
	}

	// One free change inside the grace window, then the cooldown applies.
	fixed, err := ApplyRegionChange(&first, blr, t0.Add(2*time.Hour))
	if err != nil {
		t.Fatalf("change inside grace: %v", err)
	}
	if !fixed.GraceUntil.IsZero() || !fixed.GeoCooldownUntil.Equal(t0.Add(2*time.Hour+GeoChangeCooldown)) {
		t.Fatalf("grace change = %+v", fixed)
	}
	if _, err := ApplyRegionChange(&fixed, hyd, t0.Add(3*time.Hour)); !errors.Is(err, ErrGeoCooldownActive) {
		t.Fatalf("second change: %v, want cooldown", err)
	}

	// After the grace, a change waits for the cooldown.
	if _, err := ApplyRegionChange(&first, blr, t0.Add(RegionChangeGrace+time.Minute)); !errors.Is(err, ErrGeoCooldownActive) {
		t.Fatalf("change after grace: %v, want cooldown", err)
	}
	later := t0.Add(GeoChangeCooldown + time.Hour)
	moved, err := ApplyRegionChange(&first, blr, later)
	if err != nil || moved.RegionSince != ISTDay(later) {
		t.Fatalf("change after cooldown = %+v, %v", moved, err)
	}

	// A tombstone keeps the cooldown: leave and rejoin elsewhere is refused, rejoining the same city is fine and starts
	// counting again from today.
	tomb, keep := WithdrawalTombstone(&first, t0.Add(48*time.Hour))
	if !keep || tomb.OptedIn || tomb.StateCode != "" || tomb.AreaID != "" || tomb.DistrictCode != "in.hyd" {
		t.Fatalf("tombstone = %+v, %v (must hold only the city and the cooldown)", tomb, keep)
	}
	if _, err := ApplyRegionChange(&tomb, blr, t0.Add(72*time.Hour)); !errors.Is(err, ErrGeoCooldownActive) {
		t.Fatalf("rejoin elsewhere: %v, want cooldown", err)
	}
	back, err := ApplyRegionChange(&tomb, hyd, t0.Add(72*time.Hour))
	if err != nil || back.RegionSince != ISTDay(t0.Add(72*time.Hour)) || !back.GraceUntil.IsZero() {
		t.Fatalf("rejoin same city = %+v, %v", back, err)
	}

	// No tombstone once the cooldown is over.
	if _, keep := WithdrawalTombstone(&first, later); keep {
		t.Fatal("tombstone kept after the cooldown")
	}
}

func TestClearRankingRegion_KeepsCooldownAndEmptiesBoards(t *testing.T) {
	repo := newMemRepo()
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()

	if _, err := svc.SetRankingRegion(ctx, "u1", "in.hyd", "idem-key-000000000001"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.SetRankingRegion(ctx, "u2", "in.hyd", "idem-key-000000000002"); err != nil {
		t.Fatal(err)
	}
	for _, c := range []string{"u1", "u2"} {
		if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: c, ActorUID: "u3", ContentID: "p-" + c, Kind: EventPostLike, At: svc.now()}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}

	vr, err := svc.ClearRankingRegion(ctx, "u1", "idem-key-000000000003")
	if err != nil {
		t.Fatal(err)
	}
	if vr.OptedIn || vr.GeoCooldownUntil.IsZero() {
		t.Fatalf("withdrawal answer = %+v, want opted out with the cooldown end", vr)
	}
	for key, snap := range repo.snapshots {
		for _, e := range snap.Entries {
			if e.UID == "u1" {
				t.Fatalf("board %s still stores the withdrawn creator", key)
			}
		}
	}
	for _, d := range repo.userRanks {
		if d.UID == "u1" {
			t.Fatalf("rank doc %s still stored for the withdrawn creator", d.BoardKey)
		}
	}
	if got := repo.snapshots[BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)]; len(got.Entries) != 1 || got.Entries[0].UID != "u2" {
		t.Fatalf("Hyderabad board after withdrawal = %+v, want only u2", got.Entries)
	}

	// Leave-and-rejoin elsewhere (after the grace window) is refused.
	svc.now = func() time.Time { return time.Date(2026, 12, 8, 10, 0, 0, 0, time.UTC) }
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.blr", "idem-key-000000000004"); err == nil {
		t.Fatal("rejoining another city right after withdrawing must hit the cooldown")
	}
}

func TestRollup_PointsDoNotFollowAMove(t *testing.T) {
	repo := newMemRepo()
	svc := newGuardTestService(t, repo, nil)
	ctx := context.Background()
	day1 := time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)
	svc.now = func() time.Time { return day1 }
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.hyd", "idem-key-000000000001"); err != nil {
		t.Fatal(err)
	}
	// 3 likes earned in Hyderabad on day 1.
	for i, p := range []string{"a", "b", "c"} {
		_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fan" + p, ContentID: "p" + p, Kind: EventPostLike, At: day1.Add(time.Duration(i) * time.Minute)})
	}
	// Day 1, two hours later: the free grace change moves u1 to Bengaluru... but it is day 1 still, so to see the reset
	// move on day 2 instead, after the grace, by expiring the cooldown in the stored profile.
	p := repo.profiles["u1"]
	p.GeoCooldownUntil, p.GraceUntil = time.Time{}, time.Time{}
	repo.profiles["u1"] = p
	day2 := day1.Add(24 * time.Hour)
	svc.now = func() time.Time { return day2 }
	if _, err := svc.SetRankingRegion(ctx, "u1", "in.blr", "idem-key-000000000002"); err != nil {
		t.Fatal(err)
	}
	_ = svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "u1", ActorUID: "fand", ContentID: "pd", Kind: EventPostLike, At: day2})

	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	blr := repo.snapshots[BoardKey(ScopeDistrict, "in.blr", WindowWeek, CategoryAll)]
	if len(blr.Entries) != 1 || blr.Entries[0].TotalPoints != PointsPostLike {
		t.Fatalf("Bengaluru board = %+v, want u1 with only the %d points earned after the move", blr.Entries, PointsPostLike)
	}
	lb, err := svc.GetLeaderboard(ctx, "u1", ScopeDistrict, "", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if lb.Viewer.TotalPoints != PointsPostLike {
		t.Fatalf("viewer points = %d, want %d", lb.Viewer.TotalPoints, PointsPostLike)
	}
}
