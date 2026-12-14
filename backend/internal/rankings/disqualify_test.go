package rankings

import (
	"context"
	"errors"
	"testing"
	"time"
)

type fakeDisqualifier struct {
	uids map[string]struct{}
	err  error
}

func (f fakeDisqualifier) LeaderboardDisqualified(context.Context, time.Time) (map[string]struct{}, error) {
	return f.uids, f.err
}

// A creator a moderator disqualified is on no board; the others rank without them.
func TestRollup_LeavesDisqualifiedCreatorsOut(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{40, 30, 20, 10})
	svc.disqualified = fakeDisqualifier{uids: map[string]struct{}{"c00": {}}}
	if _, err := svc.RunRollup(context.Background()); err != nil {
		t.Fatal(err)
	}
	b := hydWeek(repo)
	if len(b.Entries) != 3 {
		t.Fatalf("entries = %d, want 3", len(b.Entries))
	}
	for _, e := range b.Entries {
		if e.UID == "c00" {
			t.Fatal("the disqualified creator is on the board")
		}
	}
	if b.Entries[0].UID != "c01" || b.Entries[0].Rank != 1 {
		t.Fatalf("top entry = %+v, want c01 at rank 1", b.Entries[0])
	}
}

// A failed read fails the run: no board is published with a disqualified creator in it.
func TestRollup_DisqualificationReadFailureFailsTheRun(t *testing.T) {
	svc, repo := rollupFixture(t, MinCreatorsPerBoard, []int{40, 30, 20})
	svc.disqualified = fakeDisqualifier{err: errors.New("firestore down")}
	if _, err := svc.RunRollup(context.Background()); err == nil {
		t.Fatal("rollup succeeded without the disqualification list")
	}
	if len(repo.snapshots) != 0 {
		t.Fatalf("boards written: %d", len(repo.snapshots))
	}
}
