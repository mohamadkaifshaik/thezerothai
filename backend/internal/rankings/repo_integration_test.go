//go:build integration

package rankings

import (
	"context"
	"errors"
	"fmt"
	"math/rand"
	"os"
	"testing"
	"time"

	"cloud.google.com/go/firestore"
)

func newIntegrationRepo(t *testing.T) (*FirestoreRepo, *firestore.Client) {
	t.Helper()
	if os.Getenv("FIRESTORE_EMULATOR_HOST") == "" {
		t.Skip("FIRESTORE_EMULATOR_HOST not set; run via `make test-int`")
	}
	client, err := firestore.NewClient(context.Background(), fmt.Sprintf("demo-test-%d", rand.Int63()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = client.Close() })
	return NewFirestoreRepo(client), client
}

func itUID(prefix string) string { return fmt.Sprintf("rank-it-%s-%d", prefix, rand.Int63()) }

func itKey(t *testing.T) string { return fmt.Sprintf("rankings-it-%d", rand.Int63()) }

func TestFirestoreRepo_GetProfiles(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	a, b, missing := itUID("a"), itUID("b"), itUID("missing")

	for _, uid := range []string{a, b} {
		p := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", UpdatedAt: now}
		if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "h-"+uid, p, now); err != nil {
			t.Fatalf("SetProfile %s: %v", uid, err)
		}
	}

	got, err := repo.GetProfiles(ctx, []string{a, b, missing, a, ""})
	if err != nil {
		t.Fatalf("GetProfiles: %v", err)
	}
	if len(got) != 2 {
		t.Fatalf("got %d profiles, want 2 (missing, duplicate and empty uids skipped)", len(got))
	}
	if !got[a].OptedIn || got[b].DistrictCode != "in.hyd" {
		t.Fatalf("unexpected profiles: %+v", got)
	}

	empty, err := repo.GetProfiles(ctx, nil)
	if err != nil || len(empty) != 0 {
		t.Fatalf("GetProfiles(nil) = %v, %v; want empty, nil", empty, err)
	}
}

func TestFirestoreRepo_SetProfileCooldownAndIdempotency(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	uid := itUID("cool")
	key := itKey(t)
	hyd := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", GeoCooldownUntil: now.Add(GeoChangeCooldown), UpdatedAt: now}

	if _, replayed, err := repo.SetProfile(ctx, uid, key, "hyd", hyd, now); err != nil || replayed {
		t.Fatalf("first SetProfile: replayed=%v err=%v", replayed, err)
	}
	if _, replayed, err := repo.SetProfile(ctx, uid, key, "hyd", hyd, now); err != nil || !replayed {
		t.Fatalf("replay: replayed=%v err=%v, want a replay", replayed, err)
	}
	if _, _, err := repo.SetProfile(ctx, uid, key, "blr", hyd, now); !errors.Is(err, ErrKeyReused) {
		t.Fatalf("same key, other body: err=%v, want ErrKeyReused", err)
	}

	blr := hyd
	blr.StateCode, blr.DistrictCode = "IN-KA", "in.blr"
	if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "blr", blr, now.Add(24*time.Hour)); !errors.Is(err, ErrGeoCooldownActive) {
		t.Fatalf("move inside cooldown: err=%v, want ErrGeoCooldownActive", err)
	}
	if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "blr", blr, now.Add(GeoChangeCooldown+time.Hour)); err != nil {
		t.Fatalf("move after cooldown: %v", err)
	}
}

func TestFirestoreRepo_RecordScoreEventDedupesAndCaps(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	creator := itUID("creator")
	beacon := itUID("beacon")
	optIn(t, repo, creator, now)

	// One attendee checks in to the same plan twice: one award.
	in := EngagementInput{CreatorUID: creator, ActorUID: itUID("att"), ContentID: beacon, Kind: EventPlanCheckIn, At: now}
	p, ok := ScoreDeltaFor(in)
	if !ok {
		t.Fatal("ScoreDeltaFor rejected a valid check-in")
	}
	for i, want := range []bool{true, false} {
		got, err := repo.RecordScoreEvent(ctx, p)
		if err != nil || got != want {
			t.Fatalf("check-in %d: recorded=%v err=%v, want %v", i, got, err, want)
		}
	}

	// The per-plan cap stops awards after MaxPlanCheckInsPerBeacon attendees.
	awarded := 1
	for i := 0; i < MaxPlanCheckInsPerBeacon+3; i++ {
		in.ActorUID = itUID("att")
		p, _ := ScoreDeltaFor(in)
		got, err := repo.RecordScoreEvent(ctx, p)
		if err != nil {
			t.Fatal(err)
		}
		if got {
			awarded++
		}
	}
	if awarded != MaxPlanCheckInsPerBeacon {
		t.Fatalf("awarded %d check-ins on one plan, want the cap %d", awarded, MaxPlanCheckInsPerBeacon)
	}

	score, err := repo.GetCreatorWindowScore(ctx, creator, RollingDays(now, 7))
	if err != nil {
		t.Fatal(err)
	}
	if want := int64(MaxPlanCheckInsPerBeacon) * PointsPlanCheckIn; score.PlansPoints != want || score.TotalPoints != want {
		t.Fatalf("window score = %+v, want %d plan points", score, want)
	}
}

func TestFirestoreRepo_ClearProfileTombstoneAndUserRanks(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	uid, other := itUID("tomb"), itUID("other")
	hyd := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", DistrictName: "Hyderabad", AreaID: "in.hyd.gachibowli", UpdatedAt: now}
	if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "hyd", hyd, now); err != nil {
		t.Fatal(err)
	}

	// Withdrawing inside the cooldown leaves a tombstone with only the city and the cooldown.
	if _, err := repo.ClearProfile(ctx, uid, itKey(t), "clear", now.Add(48*time.Hour)); err != nil {
		t.Fatal(err)
	}
	tomb, err := repo.GetProfile(ctx, uid)
	if err != nil || tomb == nil {
		t.Fatalf("tombstone missing: %v", err)
	}
	if tomb.OptedIn || tomb.StateCode != "" || tomb.AreaID != "" || tomb.DistrictName != "" || tomb.DistrictCode != "in.hyd" || !tomb.GeoCooldownUntil.Equal(now.Add(GeoChangeCooldown)) {
		t.Fatalf("tombstone = %+v", tomb)
	}

	// Rejoining another city is refused; the same city is allowed.
	blr := hyd
	blr.StateCode, blr.DistrictCode, blr.AreaID = "IN-KA", "in.blr", ""
	if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "blr", blr, now.Add(72*time.Hour)); !errors.Is(err, ErrGeoCooldownActive) {
		t.Fatalf("rejoin elsewhere: %v, want cooldown", err)
	}
	if _, _, err := repo.SetProfile(ctx, uid, itKey(t), "hyd2", hyd, now.Add(72*time.Hour)); err != nil {
		t.Fatalf("rejoin same city: %v", err)
	}

	// Withdrawing after the cooldown deletes the doc.
	if _, err := repo.ClearProfile(ctx, uid, itKey(t), "clear2", now.Add(GeoChangeCooldown+time.Hour)); err != nil {
		t.Fatal(err)
	}
	if p, err := repo.GetProfile(ctx, uid); err != nil || p != nil {
		t.Fatalf("profile after late withdrawal = %+v, %v; want deleted", p, err)
	}

	// DeleteUserRanks removes only this user's docs.
	var docs []UserRankDoc
	for _, u := range []string{uid, other} {
		for _, w := range []Window{WindowWeek, WindowMonth} {
			docs = append(docs, UserRankDoc{UID: u, BoardKey: BoardKey(ScopeDistrict, "in.hyd", w, CategoryAll), Scope: ScopeDistrict, GeoCode: "in.hyd", Window: w, Category: CategoryAll, Rank: 1})
		}
	}
	if err := repo.PutUserRanks(ctx, docs); err != nil {
		t.Fatal(err)
	}
	if err := repo.DeleteUserRanks(ctx, uid); err != nil {
		t.Fatal(err)
	}
	for _, w := range []Window{WindowWeek, WindowMonth} {
		key := BoardKey(ScopeDistrict, "in.hyd", w, CategoryAll)
		if d, err := getRank(ctx, repo, uid, key); err != nil || d != nil {
			t.Fatalf("withdrawn user's rank %s = %+v, %v", key, d, err)
		}
		if d, err := getRank(ctx, repo, other, key); err != nil || d == nil {
			t.Fatalf("other user's rank %s gone: %v", key, err)
		}
	}
}

func optIn(t *testing.T, repo *FirestoreRepo, uid string, now time.Time) {
	t.Helper()
	p := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", DistrictCode: "in.hyd", UpdatedAt: now}
	if _, _, err := repo.SetProfile(context.Background(), uid, itKey(t), "h-"+uid, p, now); err != nil {
		t.Fatal(err)
	}
}

func TestFirestoreRepo_ScoringV2(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	creator, stranger, fan := itUID("c"), itUID("s"), itUID("fan")
	optIn(t, repo, creator, now)
	day := func() int64 {
		s, err := repo.GetCreatorWindowScore(ctx, creator, []string{ISTDay(now)})
		if err != nil {
			t.Fatal(err)
		}
		return s.TotalPoints
	}
	record := func(in EngagementInput) bool {
		t.Helper()
		in.At = now
		p, ok := ScoreDeltaFor(in)
		if !ok {
			t.Fatalf("ScoreDeltaFor(%+v) rejected", in)
		}
		got, err := repo.RecordScoreEvent(ctx, p)
		if err != nil {
			t.Fatal(err)
		}
		return got
	}

	// A creator who is not opted in gets no writes at all.
	if record(EngagementInput{CreatorUID: stranger, ActorUID: fan, ContentID: "p0", Kind: EventPostLike}) {
		t.Fatal("scored a creator who is not opted in")
	}
	if s, _ := repo.GetCreatorWindowScore(ctx, stranger, []string{ISTDay(now)}); s.TotalPoints != 0 {
		t.Fatalf("stranger day = %+v", s)
	}

	// Pair cap: 7 comments x 3 pts from one fan stop at 18 (the 7th would make 21 > 20).
	for i := 0; i < 7; i++ {
		record(EngagementInput{CreatorUID: creator, ActorUID: fan, ContentID: fmt.Sprintf("p%d", i), SourceID: fmt.Sprintf("r%d", i), Kind: EventPostComment})
	}
	if got := day(); got != 18 {
		t.Fatalf("pair-capped day = %d, want 18", got)
	}

	// Revoke: deleting reply r0 takes its 3 points back; a second revoke is a no-op.
	if n, err := repo.RevokeContentEvents(ctx, "r0"); err != nil || n != 1 {
		t.Fatalf("RevokeContentEvents = %d, %v", n, err)
	}
	if n, _ := repo.RevokeContentEvents(ctx, "r0"); n != 0 {
		t.Fatalf("second revoke = %d", n)
	}
	if got := day(); got != 15 {
		t.Fatalf("after reply delete = %d, want 15", got)
	}

	// Unlike: another fan's like is taken back, and a re-like scores again.
	fan2 := itUID("fan2")
	record(EngagementInput{CreatorUID: creator, ActorUID: fan2, ContentID: "p1", Kind: EventPostLike})
	keys, kinds, _ := RevokeKeysFor(RevokeInput{ActorUID: fan2, ContentID: "p1", Action: "like"})
	if ok, err := repo.RevokeScoreEvent(ctx, keys, kinds); err != nil || !ok {
		t.Fatalf("RevokeScoreEvent = %v, %v", ok, err)
	}
	if got := day(); got != 15 {
		t.Fatalf("after unlike = %d, want 15", got)
	}
	if !record(EngagementInput{CreatorUID: creator, ActorUID: fan2, ContentID: "p1", Kind: EventPostLike}) || day() != 17 {
		t.Fatalf("re-like not scored: day = %d", day())
	}

	// Organiser cap: a 4th distinct plan the same day does not score.
	for i := 0; i < 4; i++ {
		got := record(EngagementInput{CreatorUID: creator, ActorUID: itUID("att"), ContentID: fmt.Sprintf("b%d", i), Kind: EventPlanCheckIn})
		if got != (i < MaxScoredPlansPerOrganiserPerDay) {
			t.Fatalf("plan %d recorded=%v", i, got)
		}
	}
}

func TestFirestoreRepo_RollupStorage(t *testing.T) {
	repo, client := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)

	// Lease: one holder at a time, taken over once expired, released only by its holder.
	name := itUID("lease")
	if ok, err := repo.AcquireLease(ctx, name, "a", now, time.Minute); err != nil || !ok {
		t.Fatalf("first acquire = %v, %v", ok, err)
	}
	if ok, _ := repo.AcquireLease(ctx, name, "b", now.Add(30*time.Second), time.Minute); ok {
		t.Fatal("second holder got a live lease")
	}
	if err := repo.ReleaseLease(ctx, name, "b"); err != nil {
		t.Fatal(err)
	}
	if ok, _ := repo.AcquireLease(ctx, name, "b", now.Add(2*time.Minute), time.Minute); !ok {
		t.Fatal("expired lease not taken over")
	}
	if err := repo.ReleaseLease(ctx, name, "b"); err != nil {
		t.Fatal(err)
	}
	if ok, _ := repo.AcquireLease(ctx, name, "c", now.Add(2*time.Minute), time.Minute); !ok {
		t.Fatal("released lease not free")
	}

	// Meta round trip.
	if err := repo.PutRollupMeta(ctx, RollupMeta{Boards: []string{"k1"}, LastSuccessAt: now, Creators: 3}); err != nil {
		t.Fatal(err)
	}
	if m, err := repo.GetRollupMeta(ctx); err != nil || m == nil || len(m.Boards) != 1 || m.Creators != 3 {
		t.Fatalf("meta = %+v, %v", m, err)
	}

	// One rank document per creator; a later run replaces the whole set.
	uid := itUID("ranks")
	k1, k2 := BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll), BoardKey(ScopeState, "IN-TG", WindowWeek, CategoryAll)
	if err := repo.PutUserRanks(ctx, []UserRankDoc{
		{UID: uid, BoardKey: k1, Rank: 2, TotalPoints: 9, UpdatedAt: now},
		{UID: uid, BoardKey: k2, Rank: 5, TotalPoints: 9, UpdatedAt: now},
	}); err != nil {
		t.Fatal(err)
	}
	docs, err := client.Collection(colUserRanks).Where("uid", "==", uid).Documents(ctx).GetAll()
	if err != nil || len(docs) != 1 || docs[0].Ref.ID != uid {
		t.Fatalf("rank documents = %d, %v; want one with the uid as id", len(docs), err)
	}
	if r, err := getRank(ctx, repo, uid, k2); err != nil || r == nil || r.Rank != 5 || r.UID != uid || r.BoardKey != k2 {
		t.Fatalf("GetUserRank = %+v, %v", r, err)
	}
	if err := repo.PutUserRanks(ctx, []UserRankDoc{{UID: uid, BoardKey: k1, Rank: 1, UpdatedAt: now}}); err != nil {
		t.Fatal(err)
	}
	if r, _ := getRank(ctx, repo, uid, k2); r != nil {
		t.Fatalf("board the creator left still ranked: %+v", r)
	}
}

func getRank(ctx context.Context, repo *FirestoreRepo, uid, key string) (*UserRankDoc, error) {
	ranks, _, err := repo.GetUserRanks(ctx, uid)
	if err != nil {
		return nil, err
	}
	r, ok := ranks[key]
	if !ok {
		return nil, nil
	}
	return &r, nil
}
