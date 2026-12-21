package rankings

import (
	"context"
	"testing"
)

// A seed account is on no board; the other creators rank without it.
func TestRollup_LeavesSeedAccountsOut(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{40, 30, 20, 10})
	svc.seedAccounts = map[string]struct{}{"c00": {}}
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	b := hydWeek(repo)
	if len(b.Entries) != 3 {
		t.Fatalf("entries = %d, want 3", len(b.Entries))
	}
	for _, e := range b.Entries {
		if e.UID == "c00" {
			t.Fatal("the seed account is on the board")
		}
	}
}

// A seed account's engagement earns the creator nothing; anyone else's still does.
func TestRecordEngagement_SeedActorEarnsNothing(t *testing.T) {
	svc, repo := rollupFixture(t, 1, []int{10})
	svc.seedAccounts = map[string]struct{}{"seedfan": {}}
	ctx := context.Background()
	at := svc.now()

	before := len(repo.events)
	if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "c00", ActorUID: "seedfan", ContentID: "p-seed", Kind: EventPostLike, At: at}); err != nil {
		t.Fatal(err)
	}
	if len(repo.events) != before {
		t.Fatalf("a seed account's like was recorded: %d events, want %d", len(repo.events), before)
	}
	if err := svc.RecordEngagement(ctx, EngagementInput{CreatorUID: "c00", ActorUID: "fan999", ContentID: "p-real", Kind: EventPostLike, At: at}); err != nil {
		t.Fatal(err)
	}
	if len(repo.events) != before+1 {
		t.Fatalf("a real fan's like was not recorded: %d events, want %d", len(repo.events), before+1)
	}
}
