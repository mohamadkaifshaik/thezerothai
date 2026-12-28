//go:build integration

package rankings

import (
	"context"
	"testing"
	"time"
)

// The state a project is in just after the City rename is deployed: profiles, daily scores and the published boards all
// carry the old names. Reads must work at once, the next rollup must carry on from the old boards, and the migration
// must leave nothing of the old names behind.
func TestIntegration_CityNames_OldDataReadsAndMigrates(t *testing.T) {
	r, client := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Now().UTC().Truncate(time.Second)
	uid, leaver := itUID("city"), itUID("leaver")

	set := func(col, id string, doc map[string]any) {
		t.Helper()
		if _, err := client.Collection(col).Doc(id).Set(ctx, doc); err != nil {
			t.Fatal(err)
		}
	}
	set(colProfiles, uid, map[string]any{
		"uid": uid, "optedIn": true, "countryCode": "IN", "countryName": "India", "stateCode": "IN-TG", "stateName": "Telangana",
		"districtCode": "in.hyd", "districtName": "Hyderabad", "geoCooldownUntil": now.Add(GeoChangeCooldown), "updatedAt": now,
	})
	set(colDaily, uid+"_"+ISTDay(now), map[string]any{
		"uid": uid, "day": ISTDay(now), "countryCode": "IN", "stateCode": "IN-TG", "districtCode": "in.hyd",
		"breakdown": map[string]any{"postsPts": 7, "totalPts": 7}, "updatedAt": now, "expireAt": now.Add(DailyScoreTTL),
	})
	oldKey := "district_in.hyd_week_all"
	set(colSnapshots, "r0_"+oldKey, map[string]any{
		"generation": "old", "boardKey": oldKey, "scope": "district", "geoCode": "in.hyd", "regionLabel": "Hyderabad",
		"window": "week", "category": "all", "updatedAt": now, "scoredCreators": 2,
		"entries": []map[string]any{{"uid": uid, "rank": 4, "totalPoints": 7}, {"uid": leaver, "rank": 5, "totalPoints": 6}},
	})
	set(colUserRanks, "r0_"+uid, map[string]any{
		"generation": "old", "uid": uid, "updatedAt": now, "expireAt": now.Add(UserRankTTL),
		"ranks": map[string]any{oldKey: map[string]any{"scope": "district", "geoCode": "in.hyd", "rank": 4}},
	})
	set(colMeta, "rollup", map[string]any{"generation": "old", "slot": 0, "boards": []string{oldKey}, "lastSuccessAt": now})

	key := BoardKey(ScopeCity, "in.hyd", WindowWeek, CategoryAll)
	p, err := r.GetProfile(ctx, uid)
	if err != nil || p == nil || p.CityCode != "in.hyd" || p.CityName != "Hyderabad" {
		t.Fatalf("old profile = %+v, %v", p, err)
	}
	if b, err := r.GetCreatorWindowScore(ctx, uid, []string{ISTDay(now)}); err != nil || b.TotalPoints != 7 {
		t.Fatalf("old daily score = %+v, %v", b, err)
	}
	if b, err := r.GetSnapshot(ctx, key); err != nil || b == nil || b.Scope != ScopeCity || b.BoardKey != key || len(b.Entries) != 2 {
		t.Fatalf("old board = %+v, %v", b, err)
	}
	if ranks, ok, err := r.GetUserRanks(ctx, uid); err != nil || !ok || ranks[key].Rank != 4 || ranks[key].Scope != ScopeCity {
		t.Fatalf("old ranks = %+v, %v, %v", ranks, ok, err)
	}
	// The cooldown of an old profile still holds.
	move := RankingProfile{UID: uid, CountryCode: "IN", StateCode: "IN-MH", CityCode: "in.pune"}
	if _, _, err := r.SetProfile(ctx, uid, itKey(t), "move", move, now); err == nil {
		t.Fatal("an old profile moved city inside its cooldown")
	}

	// Someone leaves before the first new rollup: only the entries change, so the cleanup below still finds the board.
	if err := r.RemoveFromSnapshot(ctx, key, leaver); err != nil {
		t.Fatal(err)
	}
	if b, err := r.GetSnapshot(ctx, key); err != nil || b == nil || len(b.Entries) != 1 || b.Entries[0].UID != uid {
		t.Fatalf("old board after a removal = %+v, %v", b, err)
	}

	dry, err := r.MigrateCityNames(ctx, true)
	if err != nil || dry.Profiles != 1 || dry.DailyScores != 1 || !dry.BoardsPending {
		t.Fatalf("dry run = %+v, %v", dry, err)
	}
	got, err := r.MigrateCityNames(ctx, false)
	if err != nil || got != dry {
		t.Fatalf("migrate = %+v, %v; dry run said %+v", got, err, dry)
	}
	for _, ref := range []string{colProfiles + "/" + uid, colDaily + "/" + uid + "_" + ISTDay(now)} {
		d, err := client.Doc(ref).Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if _, still := d.Data()["districtCode"]; still || d.Data()["cityCode"] != "in.hyd" {
			t.Fatalf("%s = %v", ref, d.Data())
		}
	}

	// The rollup publishes under the new keys and keeps the previous rank; then the old boards can go.
	svc := NewService(Deps{Repo: r, Now: func() time.Time { return now.Add(time.Minute) }, MinCreatorsPerBoard: 1, MinPeopleForRank: 1})
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	if b, err := r.GetSnapshot(ctx, key); err != nil || b == nil || len(b.Entries) != 1 || b.Entries[0].PreviousRank != 4 {
		t.Fatalf("board after rollup = %+v, %v", b, err)
	}
	if got, err = r.MigrateCityNames(ctx, false); err != nil || got != (CityNamesMigration{Boards: 1}) {
		t.Fatalf("second migrate = %+v, %v", got, err)
	}
	if got, err = r.MigrateCityNames(ctx, false); err != nil || got != (CityNamesMigration{}) {
		t.Fatalf("repeat migrate = %+v, %v", got, err)
	}
	if b, err := r.GetSnapshot(ctx, key); err != nil || b == nil || len(b.Entries) != 1 {
		t.Fatalf("board after cleanup = %+v, %v", b, err)
	}
}
