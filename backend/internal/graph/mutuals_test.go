package graph

import (
	"context"
	"fmt"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

// mutualsFixture: uid-1 follows f00..f(n-1) in that order (f(n-1) newest). Every followee whose index is in followsT
// follows uid-t. uid-t and every followee are ACTIVE.
func mutualsFixture(n int, followsT func(i int) bool) (*fakeRepo, *fakeDirectory) {
	repo := newFakeRepo()
	dir := &fakeDirectory{profiles: map[string]identity.Profile{"uid-t": activeProfile("uid-t", time.Now()), "uid-1": activeProfile("uid-1", time.Now())}}
	following := make([]string, n)
	set := map[string]bool{}
	for i := range n {
		uid := fmt.Sprintf("f%03d", i)
		following[i] = uid
		set[uid] = true
		dir.profiles[uid] = activeProfile(uid, time.Now())
		if followsT(i) {
			repo.edges = append(repo.edges, Edge{DocID: uid + "_uid-t", FollowerID: uid, FolloweeID: "uid-t", CreatedAt: time.Unix(int64(1000+i), 0)})
		}
	}
	snap := Snapshot{Following: set, Blocked: map[string]bool{}, Muted: map[string]bool{}, BlockedBy: map[string]bool{}, Requested: map[string]bool{}}
	repo.lists = map[string]Lists{"uid-1": {Snapshot: snap, Following: following}}
	repo.snapshots["uid-1"] = snap
	return repo, dir
}

func TestListMutuals_NewestFirstAndPaged(t *testing.T) {
	repo, dir := mutualsFixture(10, func(i int) bool { return i%2 == 0 }) // f000 f002 ... f008
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	ctx := context.Background()

	p1, err := svc.ListMutuals(ctx, "uid-1", "uid-t", 3, "")
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(uidsOf(p1)); got != "[f008 f006 f004]" || p1.NextPageToken == "" {
		t.Fatalf("p1 = %s token=%q", got, p1.NextPageToken)
	}
	if !p1.Items[0].Relationship.isFollowingState() || p1.Items[0].Since.IsZero() {
		t.Fatalf("row relationship/since not set: %+v", p1.Items[0])
	}
	p2, err := svc.ListMutuals(ctx, "uid-1", "uid-t", 3, p1.NextPageToken)
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(uidsOf(p2)); got != "[f002 f000]" {
		t.Fatalf("p2 = %s", got)
	}
	if p2.NextPageToken != "" {
		t.Fatalf("p2 token = %q, want end of list", p2.NextPageToken)
	}
}

func (r Relationship) isFollowingState() bool { return r.FollowState == FollowStateFollowing }

func TestListMutuals_ScanIsBounded(t *testing.T) {
	// 400 followees, only the oldest follows the target: one call scans at most 10 chunks and returns a short page
	// that continues.
	repo, dir := mutualsFixture(400, func(i int) bool { return i == 0 })
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	ctx := context.Background()

	p, err := svc.ListMutuals(ctx, "uid-1", "uid-t", 20, "")
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Items) != 0 || p.NextPageToken == "" {
		t.Fatalf("first call = %v token=%q, want an empty page that continues", uidsOf(p), p.NextPageToken)
	}
	if repo.amongCalls != mutualsMaxChunks {
		t.Fatalf("queries = %d, want %d", repo.amongCalls, mutualsMaxChunks)
	}
	p, err = svc.ListMutuals(ctx, "uid-1", "uid-t", 20, p.NextPageToken)
	if err != nil {
		t.Fatal(err)
	}
	if fmt.Sprint(uidsOf(p)) != "[f000]" || p.NextPageToken != "" {
		t.Fatalf("second call = %v token=%q", uidsOf(p), p.NextPageToken)
	}
}

func TestListMutuals_DropsBlockedRowsAndRefusesBlockers(t *testing.T) {
	repo, dir := mutualsFixture(4, func(int) bool { return true })
	l := repo.lists["uid-1"]
	l.Snapshot.Blocked = map[string]bool{"f003": true}
	l.Snapshot.BlockedBy = map[string]bool{"f002": true}
	repo.lists["uid-1"] = l
	repo.snapshots["uid-1"] = l.Snapshot
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})

	p, err := svc.ListMutuals(context.Background(), "uid-1", "uid-t", 10, "")
	if err != nil {
		t.Fatal(err)
	}
	if got := fmt.Sprint(uidsOf(p)); got != "[f001 f000]" {
		t.Fatalf("rows = %s, want blocked either way dropped", got)
	}

	// The target blocked the caller: NOT_FOUND, as for ListFollowers.
	l.Snapshot.BlockedBy = map[string]bool{"uid-t": true}
	repo.lists["uid-1"] = l
	repo.snapshots["uid-1"] = l.Snapshot
	svc = newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	_, err = svc.ListMutuals(context.Background(), "uid-1", "uid-t", 10, "")
	assertAPIErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
}

func TestListMutuals_TokenIsBoundToCallerAndTarget(t *testing.T) {
	repo, dir := mutualsFixture(10, func(int) bool { return true })
	dir.profiles["uid-u"] = activeProfile("uid-u", time.Now())
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	p, err := svc.ListMutuals(context.Background(), "uid-1", "uid-t", 2, "")
	if err != nil {
		t.Fatal(err)
	}
	_, err = svc.ListMutuals(context.Background(), "uid-1", "uid-u", 2, p.NextPageToken)
	assertAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
}

func TestListMutuals_Validation(t *testing.T) {
	repo, dir := mutualsFixture(1, func(int) bool { return true })
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	_, err := svc.ListMutuals(context.Background(), "uid-1", "bad id!", 10, "")
	assertAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION)
	_, err = svc.ListMutuals(context.Background(), "uid-1", "uid-gone", 10, "")
	assertAPIErr(t, err, connect.CodeNotFound, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED)
}
