//go:build integration

package rankings

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"math/rand"
	"os"
	"strings"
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
		p := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", CityCode: "in.hyd", UpdatedAt: now}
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
	if !got[a].OptedIn || got[b].CityCode != "in.hyd" {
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
	hyd := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", CityCode: "in.hyd", GeoCooldownUntil: now.Add(GeoChangeCooldown), UpdatedAt: now}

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
	blr.StateCode, blr.CityCode = "IN-KA", "in.blr"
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
	hyd := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", CityCode: "in.hyd", CityName: "Hyderabad", AreaID: "in.hyd.gachibowli", UpdatedAt: now}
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
	if tomb.OptedIn || tomb.StateCode != "" || tomb.AreaID != "" || tomb.CityName != "" || tomb.CityCode != "in.hyd" || !tomb.GeoCooldownUntil.Equal(now.Add(GeoChangeCooldown)) {
		t.Fatalf("tombstone = %+v", tomb)
	}

	// Rejoining another city is refused; the same city is allowed.
	blr := hyd
	blr.StateCode, blr.CityCode, blr.AreaID = "IN-KA", "in.blr", ""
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
			docs = append(docs, UserRankDoc{UID: u, BoardKey: BoardKey(ScopeCity, "in.hyd", w, CategoryAll), Scope: ScopeCity, GeoCode: "in.hyd", Window: w, Category: CategoryAll, Rank: 1})
		}
	}
	if err := repo.PutUserRanks(ctx, docs); err != nil {
		t.Fatal(err)
	}
	if err := repo.DeleteUserRanks(ctx, uid); err != nil {
		t.Fatal(err)
	}
	for _, w := range []Window{WindowWeek, WindowMonth} {
		key := BoardKey(ScopeCity, "in.hyd", w, CategoryAll)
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
	p := RankingProfile{UID: uid, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", CityCode: "in.hyd", UpdatedAt: now}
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

	// One fan comments on 7 posts at 3 pts each: only the first 3 posts take points from them in a day.
	for i := 0; i < 7; i++ {
		record(EngagementInput{CreatorUID: creator, ActorUID: fan, ContentID: fmt.Sprintf("p%d", i), SourceID: fmt.Sprintf("r%d", i), Kind: EventPostComment})
	}
	if got := day(); got != 9 {
		t.Fatalf("pair-capped day = %d, want 9", got)
	}

	// Revoke: deleting reply r0 takes its 3 points back; a second revoke is a no-op.
	if n, err := repo.RevokeContentEvents(ctx, "r0"); err != nil || n != 1 {
		t.Fatalf("RevokeContentEvents = %d, %v", n, err)
	}
	if n, _ := repo.RevokeContentEvents(ctx, "r0"); n != 0 {
		t.Fatalf("second revoke = %d", n)
	}
	if got := day(); got != 6 {
		t.Fatalf("after reply delete = %d, want 6", got)
	}

	// Unlike: another fan's like is taken back, and a re-like scores again.
	fan2 := itUID("fan2")
	record(EngagementInput{CreatorUID: creator, ActorUID: fan2, ContentID: "p1", Kind: EventPostLike})
	keys, kinds, _ := RevokeKeysFor(RevokeInput{ActorUID: fan2, ContentID: "p1", Action: "like"})
	if ok, err := repo.RevokeScoreEvent(ctx, keys, kinds); err != nil || !ok {
		t.Fatalf("RevokeScoreEvent = %v, %v", ok, err)
	}
	if got := day(); got != 6 {
		t.Fatalf("after unlike = %d, want 6", got)
	}
	if !record(EngagementInput{CreatorUID: creator, ActorUID: fan2, ContentID: "p1", Kind: EventPostLike}) || day() != 8 {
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
	k1, k2 := BoardKey(ScopeCity, "in.hyd", WindowWeek, CategoryAll), BoardKey(ScopeState, "IN-TG", WindowWeek, CategoryAll)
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

func TestPublicationAndSameDayMove(t *testing.T) {
	r, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Now().UTC()
	uid := itUID("creator")
	optIn(t, r, uid, now)
	score := func(id string) RecordEventParams {
		p, ok := ScoreDeltaFor(EngagementInput{CreatorUID: uid, ActorUID: itUID("fan"), ContentID: id, Kind: EventPostLike, At: now})
		if !ok {
			t.Fatal("score rejected")
		}
		if accepted, err := r.RecordScoreEvent(ctx, p); err != nil || !accepted {
			t.Fatalf("score: %v %v", accepted, err)
		}
		return p
	}
	old := score("before")
	svc := NewService(Deps{Repo: r, Now: func() time.Time { return now }, MinCreatorsPerBoard: 1, MinPeopleForRank: 1})
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	meta, err := r.GetRollupMeta(ctx)
	if err != nil || meta == nil || meta.Generation == "" {
		t.Fatalf("missing generation %v", err)
	}
	key := BoardKey(ScopeGlobal, "GLOBAL", WindowWeek, CategoryAll)
	snap, err := r.GetSnapshot(ctx, key)
	if err != nil || snap == nil || len(snap.Entries) != 1 || snap.Generation != meta.Generation {
		t.Fatalf("global board %v %v", snap, err)
	}
	if _, _, err := r.SetProfile(ctx, uid, itKey(t), "move", RankingProfile{UID: uid, CountryCode: "IN", StateCode: "IN-MH", CityCode: "in.pune"}, now.Add(time.Second)); err != nil {
		t.Fatal(err)
	}
	fresh := score("after")
	if n, err := r.RevokeContentEvents(ctx, old.ContentID); err != nil || n != 1 {
		t.Fatalf("revoke: %d %v", n, err)
	}
	b, err := r.GetCreatorWindowScore(ctx, uid, []string{ISTDay(now)})
	if err != nil || b.TotalPoints != fresh.Delta.TotalPoints {
		t.Fatalf("post-move points %+v %v", b, err)
	}
	if _, err := svc.RunRollup(ctx); err != nil {
		t.Fatal(err)
	}
	oldCtx := withEdition(ctx, meta, nil)
	previous, err := r.GetSnapshot(oldCtx, key)
	if err != nil || previous == nil || previous.Generation != meta.Generation {
		t.Fatalf("mixed generations %v %v", previous, err)
	}
	nowBoard, err := r.GetSnapshot(ctx, key)
	if err != nil || nowBoard == nil || nowBoard.Generation == meta.Generation {
		t.Fatalf("stale generation %v %v", nowBoard, err)
	}
}

func TestInterruptedPublicationKeepsLastSuccessfulEdition(t *testing.T) {
	r, _ := newIntegrationRepo(t)
	ctx := t.Context()
	now := time.Now().UTC()
	uid := itUID("reader")
	key := BoardKey(ScopeGlobal, "GLOBAL", WindowWeek, CategoryAll)
	snapshot := BoardSnapshot{BoardKey: key, Entries: []SnapshotEntry{{UID: uid, Rank: 1}}}
	write := func(ctx context.Context, rank int32) {
		t.Helper()
		snapshot.Entries[0].Rank = rank
		if err := r.PutSnapshot(ctx, snapshot); err != nil {
			t.Fatal(err)
		}
		if err := r.PutUserRanks(ctx, []UserRankDoc{{UID: uid, BoardKey: key, Rank: rank, UpdatedAt: now}}); err != nil {
			t.Fatal(err)
		}
	}
	// Legacy, unversioned documents remain readable during the first upgrade.
	write(ctx, 1)
	p := &publication{generation: itUID("worker"), slot: 1, docs: map[string]BoardSnapshot{}}
	if got, err := r.AcquireLease(ctx, rollupLeaseName, p.generation, now, time.Minute); err != nil || !got {
		t.Fatalf("acquire lease: %v %v", got, err)
	}
	staged := withEdition(ctx, nil, p)
	write(staged, 2)
	// A scheduler retry takes over after the original worker stops responding.
	if got, err := r.AcquireLease(ctx, rollupLeaseName, "retry", now.Add(2*time.Minute), time.Minute); err != nil || !got {
		t.Fatalf("take over lease: %v %v", got, err)
	}
	if err := r.PutUserRanks(staged, []UserRankDoc{{UID: uid, BoardKey: key}}); err == nil {
		t.Fatal("stale worker could overwrite the replacement's slot")
	}
	if err := r.PutRollupMeta(staged, RollupMeta{Boards: []string{key}}); err == nil {
		t.Fatal("stale worker could publish")
	}
	board, err := r.GetSnapshot(ctx, key)
	if err != nil || board == nil || len(board.Entries) != 1 || board.Entries[0].Rank != 1 {
		t.Fatalf("partial board exposed: %+v %v", board, err)
	}
	ranks, ok, err := r.GetUserRanks(ctx, uid)
	if err != nil || !ok || ranks[key].Rank != 1 {
		t.Fatalf("partial personal rank exposed: %+v %v", ranks, err)
	}
}

func TestDeletedActorAwardErasure(t *testing.T) {
	ctx := context.Background()
	r, _ := newIntegrationRepo(t)
	now := time.Now().UTC()
	uid, actor := itUID("creator"), itUID("actor")
	optIn(t, r, uid, now)
	p, _ := ScoreDeltaFor(EngagementInput{CreatorUID: uid, ActorUID: actor, ContentID: "post", Kind: EventPostLike, At: now})
	if ok, err := r.RecordScoreEvent(ctx, p); err != nil || !ok {
		t.Fatalf("score %v %v", ok, err)
	}
	for range 2 {
		if err := r.PurgeUser(ctx, actor); err != nil {
			t.Fatal(err)
		}
	}
	score, err := r.GetCreatorWindowScore(ctx, uid, []string{ISTDay(now)})
	if err != nil || score.TotalPoints != 0 {
		t.Fatalf("erased actor still counted %+v %v", score, err)
	}
}

// The week's limit, the best 3 of a day and the people behind them, as stored and read back.
func TestFirestoreRepo_FairScoring(t *testing.T) {
	repo, _ := newIntegrationRepo(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	creator, fan := itUID("c"), itUID("fan")
	optIn(t, repo, creator, now)
	record := func(actor, content string, kind EventKind, at time.Time) bool {
		t.Helper()
		p, _ := ScoreDeltaFor(EngagementInput{CreatorUID: creator, ActorUID: actor, ContentID: content, Kind: kind, At: at})
		ok, err := repo.RecordScoreEvent(ctx, p)
		if err != nil {
			t.Fatal(err)
		}
		return ok
	}

	// One fan: 25 for a check-in and 8 for a video leave 7 of the 40, on any day of the 7.
	if !record(fan, itUID("b"), EventPlanCheckIn, now) || !record(fan, itUID("v"), EventVideoWatch, now) {
		t.Fatal("first awards not scored")
	}
	if record(fan, itUID("v"), EventVideoWatch, now.AddDate(0, 0, 6)) || record(fan, itUID("b"), EventPlanCheckIn, now.AddDate(0, 0, 6)) {
		t.Fatal("scored past the week's limit")
	}
	if !record(fan, itUID("v"), EventVideoWatch, now.AddDate(0, 0, 7)) {
		t.Fatal("the room did not come back after 7 days")
	}

	// Four posts with 4, 3, 2 and 1 likes on another day: the best three count.
	day := now.AddDate(0, 0, 1)
	var best string
	for likes := 4; likes > 0; likes-- {
		post := itUID("p")
		if likes == 4 {
			best = post
		}
		for range likes {
			record(itUID("liker"), post, EventPostLike, day)
		}
	}
	total := func() int64 {
		b, err := repo.GetCreatorWindowScore(ctx, creator, []string{ISTDay(day)})
		if err != nil {
			t.Fatal(err)
		}
		return b.TotalPoints
	}
	if got := total(); got != 18 {
		t.Fatalf("best three = %d, want 18", got)
	}

	// The rollup's read has the people and leaves the posts out.
	people := func() (n int) {
		err := repo.StreamDailyScoresInDays(ctx, []string{ISTDay(day)}, func(d DailyScore) error {
			if d.UID == creator {
				n = len(d.Tally.People)
				if len(d.Tally.Items) != 0 || d.Breakdown.TotalPoints == 0 || d.CityCode == "" || d.UpdatedAt.IsZero() {
					t.Fatalf("streamed day = %+v", d)
				}
			}
			return nil
		})
		if err != nil {
			t.Fatal(err)
		}
		return n
	}
	if got := people(); got != 10 {
		t.Fatalf("people = %d, want 10", got)
	}
	if n, err := repo.RevokeContentEvents(ctx, best); err != nil || n != 4 {
		t.Fatalf("RevokeContentEvents = %d, %v", n, err)
	}
	if total() != 12 || people() != 6 {
		t.Fatalf("after the best was deleted = %d points from %d people, want 12 from 6", total(), people())
	}

	// The creator's export does not say who watched.
	var out bytes.Buffer
	if err := repo.ExportUser(ctx, creator, &out); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(out.String(), fan) || !strings.Contains(out.String(), "dailyScores") {
		t.Fatalf("export = %s", out.String())
	}
	// An erased fan is gone from the creator's days.
	if err := repo.PurgeUser(ctx, fan); err != nil {
		t.Fatal(err)
	}
	if err := repo.StreamDailyScoresInDays(ctx, []string{ISTDay(now)}, func(d DailyScore) error {
		if _, ok := d.Tally.People[fan]; ok {
			t.Fatal("the erased fan is still named")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
}

// A deleted post gives back every like it carried. They go in batches, not one write each: DeletePost waits for this, and a
// post with thousands of likes would never finish.
func TestRevokeContentEvents_TakesAwardsBackInBatches(t *testing.T) {
	repo, client := newIntegrationRepo(t)
	ctx := context.Background()
	const awards = 120
	first := time.Date(2026, 12, 30, 9, 0, 0, 0, time.UTC)
	creator, post, kept := itUID("creator"), "1000000000000000951", "1000000000000000952"
	if _, _, err := repo.SetProfile(ctx, creator, itKey(t), "h", RankingProfile{UID: creator, OptedIn: true, CountryCode: "IN", StateCode: "IN-TG", CityCode: "in.hyd", UpdatedAt: first}, first); err != nil {
		t.Fatal(err)
	}
	record := func(actor, content string, at time.Time) {
		t.Helper()
		p, ok := ScoreDeltaFor(EngagementInput{CreatorUID: creator, ActorUID: actor, ContentID: content, Kind: EventPostLike, At: at})
		if !ok {
			t.Fatal("a like is not scored")
		}
		if got, err := repo.RecordScoreEvent(ctx, p); err != nil || !got {
			t.Fatalf("record = %v, %v", got, err)
		}
	}
	for i := range awards { // over two days
		record(fmt.Sprintf("fan-%03d", i), post, first.Add(time.Duration(i%2)*24*time.Hour))
	}
	record("fan-kept", kept, first)
	days := []string{ISTDay(first), ISTDay(first.Add(24 * time.Hour))}

	if n, err := repo.RevokeContentEvents(ctx, post); err != nil || n != awards {
		t.Fatalf("RevokeContentEvents = %d, %v, want %d", n, err, awards)
	}
	one, _ := ScoreDeltaFor(EngagementInput{CreatorUID: creator, ActorUID: "fan-kept", ContentID: kept, Kind: EventPostLike, At: first})
	if b, err := repo.GetCreatorWindowScore(ctx, creator, days); err != nil || b.TotalPoints != one.Delta.TotalPoints {
		t.Fatalf("points left = %+v, %v, want only the other post's like", b, err)
	}
	docs, err := client.Collection(colEvents).Where("contentId", "==", post).Documents(ctx).GetAll()
	if err != nil || len(docs) != awards {
		t.Fatalf("%d ledger entries, %v", len(docs), err)
	}
	commits := map[time.Time]bool{}
	for _, d := range docs {
		if revoked, _ := d.DataAt("revoked"); revoked != true {
			t.Fatalf("award %s is still live", d.Ref.ID)
		}
		commits[d.UpdateTime] = true
	}
	if len(commits) > 2 {
		t.Fatalf("%d awards took %d commits, want at most 2", awards, len(commits))
	}
	if n, err := repo.RevokeContentEvents(ctx, post); err != nil || n != 0 {
		t.Fatalf("a second run took back %d, %v", n, err)
	}
}
