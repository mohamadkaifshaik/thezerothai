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
