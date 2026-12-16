package rankings

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"
)

// fakeBlocks hides the pairs in hidden (viewer -> creator, either block direction already folded in by the caller).
type fakeBlocks struct {
	hidden map[string]map[string]bool
	err    error
	calls  int
}

func (f *fakeBlocks) HiddenByBlock(_ context.Context, viewer string, uids []string) (map[string]bool, error) {
	f.calls++
	if f.err != nil {
		return nil, f.err
	}
	out := map[string]bool{}
	for _, u := range uids {
		if f.hidden[viewer][u] {
			out[u] = true
		}
	}
	return out, nil
}

func blockBoard(repo *memRepo) {
	repo.profiles["u1"] = optedIn("u1", "in.hyd", "IN-TG")
	repo.profiles["u2"] = optedIn("u2", "in.hyd", "IN-TG")
	repo.profiles["u3"] = optedIn("u3", "in.hyd", "IN-TG")
	key := BoardKey(ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	repo.snapshots[key] = BoardSnapshot{
		BoardKey: key, Scope: ScopeDistrict, GeoCode: "in.hyd", Window: WindowWeek, Category: CategoryAll,
		Entries: []SnapshotEntry{
			{Rank: 1, UID: "u2", TotalPoints: 90, ActivePlanTitle: "Run", ActivePlanVenue: "Lake"},
			{Rank: 2, UID: "u1", TotalPoints: 50},
			{Rank: 3, UID: "u3", TotalPoints: 40},
		},
	}
}

func TestGetLeaderboard_HidesCreatorsBlockedEitherWay(t *testing.T) {
	repo := newMemRepo()
	blockBoard(repo)
	svc := newGuardTestService(t, repo, nil)
	blocks := &fakeBlocks{hidden: map[string]map[string]bool{"u3": {"u2": true}}}
	svc.blocks = blocks

	lb, err := svc.GetLeaderboard(context.Background(), "u3", ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	for _, e := range lb.Entries {
		if e.UID == "u2" {
			t.Fatalf("a creator hidden by a block is on the board (with plan venue %q)", e.ActivePlanVenue)
		}
	}
	if len(lb.Entries) != 2 {
		t.Fatalf("entries = %+v, want u1 and u3", lb.Entries)
	}

	// Another viewer, with no block, still sees u2.
	lb, err = svc.GetLeaderboard(context.Background(), "u1", ScopeDistrict, "in.hyd", WindowWeek, CategoryAll)
	if err != nil {
		t.Fatal(err)
	}
	if len(lb.Entries) != 3 {
		t.Fatalf("unblocked viewer entries = %d, want 3", len(lb.Entries))
	}
}

func TestGetLeaderboard_BlockLookupErrorFailsClosed(t *testing.T) {
	repo := newMemRepo()
	blockBoard(repo)
	svc := newGuardTestService(t, repo, nil)
	svc.blocks = &fakeBlocks{err: errors.New("graph unavailable")}
	if _, err := svc.GetLeaderboard(context.Background(), "u3", ScopeDistrict, "in.hyd", WindowWeek, CategoryAll); err == nil {
		t.Fatal("want an error when the block lookup fails, got a board")
	}
}

func TestGetCreatorBreakdown_BlockedEitherWayIsNotFound(t *testing.T) {
	repo := newMemRepo()
	blockBoard(repo)
	svc := newGuardTestService(t, repo, nil)
	svc.blocks = &fakeBlocks{hidden: map[string]map[string]bool{"u3": {"u2": true}}}
	ctx := context.Background()

	_, err := svc.GetCreatorBreakdown(ctx, "u3", "u2", WindowWeek)
	if err == nil || apiCode(t, err) != connect.CodeNotFound {
		t.Fatalf("blocked creator breakdown: err = %v, want NotFound", err)
	}
	// Byte-identical to a missing creator.
	_, missing := svc.GetCreatorBreakdown(ctx, "u3", "nobody", WindowWeek)
	if err.Error() != missing.Error() {
		t.Fatalf("blocked = %q, missing = %q: must not differ", err, missing)
	}
	if _, err := svc.GetCreatorBreakdown(ctx, "u1", "u2", WindowWeek); err != nil {
		t.Fatalf("unblocked viewer: %v", err)
	}
}
