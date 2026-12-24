package graph

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// fakeRepo is an in-memory Repo for service-layer unit tests (table-driven, fakes).
// Follow/Unfollow (and Block/Mute/etc. as later tickets land) are controlled via the *Result/*Err fields so
// each test can pin exactly what the "transaction" would have decided, without a real Firestore emulator.
type fakeRepo struct {
	snapshots map[string]Snapshot
	err       error
	calls     int

	amongMu    sync.Mutex // ListEdgesToAmong runs in parallel
	batchCalls int
	batchUIDs  [][]string
	batchErr   error
	// batchErrOnCall makes only that batched call (1-based) fail with batchErr.
	batchErrOnCall int

	followResult   Relationship
	followOutcome  MutationOutcome
	followErr      error
	followCalls    int
	lastFollowArgs []interface{}

	unfollowChanged bool
	unfollowErr     error
	unfollowCalls   int

	withdrawChanged bool
	withdrawErr     error
	withdrawCalls   int

	amongCalls int

	healChanged bool
	healErr     error
	healCalls   int

	blockResult BlockResult
	blockErr    error
	blockCalls  int

	unblockRel     Relationship
	unblockChanged bool
	unblockErr     error
	unblockCalls   int

	muteResult  Relationship
	muteOutcome MutationOutcome
	muteErr     error
	muteCalls   int

	unmuteRel     Relationship
	unmuteChanged bool
	unmuteErr     error
	unmuteCalls   int

	lists     map[string]Lists
	listCalls int

	removeCalls []removeCall
	removeErr   error

	lastPurgeCP Checkpoint
	purgeNext   Checkpoint
	purgeDone   bool
	purgeErr    error

	edges         []Edge
	edgeCalls     int
	lastEdgeQuery EdgeQuery

	// followEdges is the set of follows/{follower}_{followee} docs FollowEdgeExists reports as present, keyed by
	// edgeKey (so a flipped argument order reads the opposite edge); edgeExistsCalls counts the point reads.
	followEdges     map[edgeKey]bool
	edgeExistsCalls int
	// edgeBatches records the followers of each FollowEdgesExist call (one call is one batched read); edgeBatchErr fails
	// every call.
	edgeBatches   [][]string
	edgeBatchErr  error
	edgeExistsErr error

	respondOutcome RespondOutcome
	respondErr     error
	respondCalls   int
	respondArgs    RespondArgs
	// respondAskActive makes the fake call RespondArgs.RequesterActive, as the transaction does for an accept.
	respondAskActive bool
	countN           int64
	countErr         error
	countCalls       int
}

func (f *fakeRepo) RespondToRequest(ctx context.Context, a RespondArgs) (RespondOutcome, error) {
	f.respondCalls++
	f.respondArgs = a
	if f.respondAskActive {
		if _, err := a.RequesterActive(ctx); err != nil {
			return "", err
		}
	}
	return f.respondOutcome, f.respondErr
}

func (f *fakeRepo) CountRequests(context.Context, string) (int64, error) {
	f.countCalls++
	return f.countN, f.countErr
}

func (f *fakeRepo) Block(_ context.Context, _, _ string, _ time.Time) (BlockResult, error) {
	f.blockCalls++
	if f.blockErr != nil {
		return BlockResult{}, f.blockErr
	}
	return f.blockResult, nil
}

func (f *fakeRepo) Unblock(_ context.Context, _, _ string, _ time.Time) (Relationship, bool, error) {
	f.unblockCalls++
	if f.unblockErr != nil {
		return Relationship{}, false, f.unblockErr
	}
	return f.unblockRel, f.unblockChanged, nil
}

func (f *fakeRepo) Mute(_ context.Context, _, _ string, _ time.Time) (Relationship, MutationOutcome, error) {
	f.muteCalls++
	if f.muteErr != nil {
		return Relationship{}, "", f.muteErr
	}
	return f.muteResult, f.muteOutcome, nil
}

func (f *fakeRepo) Unmute(_ context.Context, _, _ string, _ time.Time) (Relationship, bool, error) {
	f.unmuteCalls++
	if f.unmuteErr != nil {
		return Relationship{}, false, f.unmuteErr
	}
	return f.unmuteRel, f.unmuteChanged, nil
}

func newFakeRepo() *fakeRepo {
	return &fakeRepo{snapshots: map[string]Snapshot{}}
}

// ListEdges filters f.edges (kept newest first by the test) the way the Firestore query would.
func (f *fakeRepo) ListEdges(_ context.Context, q EdgeQuery) ([]Edge, error) {
	f.edgeCalls++
	f.lastEdgeQuery = q
	if f.err != nil {
		return nil, f.err
	}
	var out []Edge
	started := q.After == nil
	for _, e := range f.edges {
		if ((q.Followers || q.Requests) && e.FolloweeID != q.UID) || (!q.Followers && !q.Requests && e.FollowerID != q.UID) {
			continue
		}
		if !started {
			started = e.DocID == q.After.DocID
			continue
		}
		if len(out) < q.Limit {
			out = append(out, e)
		}
	}
	return out, nil
}

// RemoveOwnArrayEntries records the call and applies it to f.lists like the real ArrayRemove.
func (f *fakeRepo) RemoveOwnArrayEntries(_ context.Context, uid, kind string, uids []string, _ time.Time) error {
	f.removeCalls = append(f.removeCalls, removeCall{uid: uid, kind: kind, uids: append([]string(nil), uids...)})
	if f.removeErr != nil {
		return f.removeErr
	}
	l := f.lists[uid]
	drop := map[string]bool{}
	for _, u := range uids {
		drop[u] = true
	}
	keep := func(in []string) []string {
		var out []string
		for _, v := range in {
			if !drop[v] {
				out = append(out, v)
			}
		}
		return out
	}
	if kind == "blocked" {
		l.Blocked = keep(l.Blocked)
	} else {
		l.Muted = keep(l.Muted)
	}
	f.lists[uid] = l
	return nil
}

func (f *fakeRepo) GetLists(_ context.Context, uid string) (Lists, error) {
	f.listCalls++
	if f.err != nil {
		return Lists{}, f.err
	}
	return f.lists[uid], nil
}

func (f *fakeRepo) GetSnapshot(_ context.Context, uid string) (Snapshot, error) {
	f.calls++
	if f.err != nil {
		return Snapshot{}, f.err
	}
	if s, ok := f.snapshots[uid]; ok {
		return s, nil
	}
	return Snapshot{Following: map[string]bool{}, Blocked: map[string]bool{}, Muted: map[string]bool{}, BlockedBy: map[string]bool{}, Requested: map[string]bool{}}, nil
}

// GetSnapshots serves the batched read from the same map; batchCalls counts calls, batchUIDs records each call's uids.
func (f *fakeRepo) GetSnapshots(_ context.Context, uids []string) (map[string]Snapshot, error) {
	f.batchCalls++
	f.batchUIDs = append(f.batchUIDs, append([]string(nil), uids...))
	if f.batchErr != nil && (f.batchErrOnCall == 0 || f.batchErrOnCall == f.batchCalls) {
		return nil, f.batchErr
	}
	out := make(map[string]Snapshot, len(uids))
	for _, u := range uids {
		out[u] = f.snapshots[u]
	}
	return out, nil
}

func (f *fakeRepo) Follow(_ context.Context, callerUID, targetUID string, now time.Time) (Relationship, MutationOutcome, error) {
	f.followCalls++
	f.lastFollowArgs = []interface{}{callerUID, targetUID, now}
	if f.followErr != nil {
		return Relationship{}, "", f.followErr
	}
	return f.followResult, f.followOutcome, nil
}

func (f *fakeRepo) WithdrawRequest(_ context.Context, _, _ string, _ time.Time) (bool, error) {
	f.withdrawCalls++
	if f.withdrawErr != nil {
		return false, f.withdrawErr
	}
	return f.withdrawChanged, nil
}

// ListEdgesToAmong serves ListMutuals from f.edges: edges into followee whose follower is in followers.
func (f *fakeRepo) ListEdgesToAmong(_ context.Context, followee string, followers []string, limit int) ([]Edge, error) {
	f.amongMu.Lock()
	f.amongCalls++
	f.amongMu.Unlock()
	in := map[string]bool{}
	for _, u := range followers {
		in[u] = true
	}
	var out []Edge
	for _, e := range f.edges {
		if e.FolloweeID == followee && in[e.FollowerID] && len(out) < limit {
			out = append(out, e)
		}
	}
	return out, nil
}

func (f *fakeRepo) HealOutgoing(_ context.Context, _, _ string, _ time.Time) (bool, error) {
	f.healCalls++
	if f.healErr != nil {
		return false, f.healErr
	}
	return f.healChanged, nil
}

func (f *fakeRepo) Unfollow(_ context.Context, _, _ string, _ time.Time) (bool, error) {
	f.unfollowCalls++
	if f.unfollowErr != nil {
		return false, f.unfollowErr
	}
	return f.unfollowChanged, nil
}

type removeCall struct {
	uid, kind string
	uids      []string
}

// fakeDirectory is a minimal identity.Directory fake.
type fakeDirectory struct {
	profiles     map[string]identity.Profile
	err          error
	forgotten    []string
	forgetCalled int
}

func (f *fakeDirectory) GetProfiles(ctx context.Context, uids []string) (map[string]identity.Profile, error) {
	out, _, err := f.LookupProfiles(ctx, uids)
	return out, err
}

// LookupProfiles mirrors the real Directory: ACTIVE -> found, no doc -> missing, other statuses -> neither.
func (f *fakeDirectory) LookupProfiles(_ context.Context, uids []string) (map[string]identity.Profile, []string, error) {
	if f.err != nil {
		return nil, nil, f.err
	}
	out := make(map[string]identity.Profile, len(uids))
	var missing []string
	for _, uid := range uids {
		p, ok := f.profiles[uid]
		switch {
		case !ok:
			missing = append(missing, uid)
		case p.Status == identity.AccountStatusActive:
			out[uid] = p
		}
	}
	return out, missing, nil
}

// ResolveHandles is unused by graph; the fake only has to satisfy identity.Directory.
func (f *fakeDirectory) ResolveHandles(context.Context, []string) (map[string]string, error) {
	return map[string]string{}, nil
}

func (f *fakeDirectory) Forget(uids ...string) {
	f.forgetCalled++
	f.forgotten = append(f.forgotten, uids...)
}

func (f *fakeDirectory) ForgetUnread(...string) {}

// fakeFlags is a minimal FlagChecker fake.
type fakeFlags struct{ on map[string]bool }

func (f *fakeFlags) Enabled(uid, name string) bool {
	if f.on == nil {
		return false
	}
	return f.on[uid+":"+name]
}

func newTestServiceWithRepo(repo Repo, flagsOn bool) *service {
	return New(Deps{
		Repo:  repo,
		Cache: NewCache(time.Minute),
		Flags: &fakeFlags{on: map[string]bool{"uid-1:graph": flagsOn, "uid-a:graph": flagsOn, "uid-b:graph": flagsOn}},
	})
}

// newTestServiceWithDirectory is newTestServiceWithRepo plus a wired identity.Directory, for RPCs (Follow,
// Unfollow) that need one.
func newTestServiceWithDirectory(repo Repo, dir identity.Directory, deps Deps) *service {
	deps.Repo = repo
	if deps.Cache == nil {
		deps.Cache = NewCache(time.Minute)
	}
	if deps.Flags == nil {
		deps.Flags = &fakeFlags{on: map[string]bool{"uid-1:graph": true, "uid-a:graph": true, "uid-b:graph": true}}
	}
	svc := New(deps)
	svc.SetDirectory(dir)
	return svc
}

func assertAPIErr(t *testing.T, err error, code connect.Code, reason commonv1.ErrorReason) {
	t.Helper()
	var ae *apierr.Error
	if !errors.As(err, &ae) {
		t.Fatalf("error is %T, want *apierr.Error", err)
	}
	if ae.Code != code {
		t.Errorf("Code = %v, want %v", ae.Code, code)
	}
	if ae.Reason != reason {
		t.Errorf("Reason = %v, want %v", ae.Reason, reason)
	}
}

func TestSnapshot_CachesOnHit(t *testing.T) {
	repo := newFakeRepo()
	repo.snapshots["uid-1"] = Snapshot{Following: map[string]bool{"uid-2": true}}
	svc := newTestServiceWithRepo(repo, true)

	s1, err := svc.Snapshot(context.Background(), "uid-1")
	if err != nil {
		t.Fatalf("Snapshot() error = %v", err)
	}
	if !s1.isFollowing("uid-2") {
		t.Fatalf("unexpected snapshot: %+v", s1)
	}
	if repo.calls != 1 {
		t.Fatalf("calls = %d, want 1", repo.calls)
	}

	if _, err := svc.Snapshot(context.Background(), "uid-1"); err != nil {
		t.Fatalf("Snapshot() error = %v", err)
	}
	if repo.calls != 1 {
		t.Errorf("calls = %d, want 1 (cache hit)", repo.calls)
	}
}

func TestSnapshot_PropagatesRepoError(t *testing.T) {
	repo := newFakeRepo()
	repo.err = errors.New("boom")
	svc := newTestServiceWithRepo(repo, true)
	if _, err := svc.Snapshot(context.Background(), "uid-1"); err == nil {
		t.Fatal("expected an error")
	}
}

// TestIsBlockedBy_TrustsViewerBlockedBy is the common case: no overflow, 0 extra reads.
func TestIsBlockedBy_TrustsViewerBlockedBy(t *testing.T) {
	repo := newFakeRepo()
	repo.snapshots["uid-a"] = Snapshot{BlockedBy: map[string]bool{"uid-b": true}}
	svc := newTestServiceWithRepo(repo, true)

	blocked, err := svc.IsBlockedBy(context.Background(), "uid-a", "uid-b")
	if err != nil {
		t.Fatalf("IsBlockedBy() error = %v", err)
	}
	if !blocked {
		t.Error("expected blocked = true")
	}
	if repo.calls != 1 {
		t.Errorf("calls = %d, want 1 (only the viewer's own graph read)", repo.calls)
	}
}

func TestIsBlockedBy_False(t *testing.T) {
	repo := newFakeRepo()
	svc := newTestServiceWithRepo(repo, true)
	blocked, err := svc.IsBlockedBy(context.Background(), "uid-a", "uid-b")
	if err != nil {
		t.Fatalf("IsBlockedBy() error = %v", err)
	}
	if blocked {
		t.Error("expected blocked = false for an unrelated pair")
	}
}

// TestIsBlockedBy_OverflowFallback: when the viewer's blockedBy may be incomplete, also check
// the target's own .blocked array — the fail-closed path.
func TestIsBlockedBy_OverflowFallback(t *testing.T) {
	repo := newFakeRepo()
	repo.snapshots["uid-a"] = Snapshot{BlockedBy: map[string]bool{}, BlockedByOverflow: true}
	repo.snapshots["uid-b"] = Snapshot{Blocked: map[string]bool{"uid-a": true}}
	svc := newTestServiceWithRepo(repo, true)

	blocked, err := svc.IsBlockedBy(context.Background(), "uid-a", "uid-b")
	if err != nil {
		t.Fatalf("IsBlockedBy() error = %v", err)
	}
	if !blocked {
		t.Error("expected the overflow fallback to find uid-a in uid-b's own .blocked array")
	}
	if repo.calls != 2 {
		t.Errorf("calls = %d, want 2 (viewer graph + target graph fallback)", repo.calls)
	}
}

func TestIsBlockedBy_OverflowButNotActuallyBlocked(t *testing.T) {
	repo := newFakeRepo()
	repo.snapshots["uid-a"] = Snapshot{BlockedBy: map[string]bool{}, BlockedByOverflow: true}
	repo.snapshots["uid-b"] = Snapshot{Blocked: map[string]bool{}}
	svc := newTestServiceWithRepo(repo, true)

	blocked, err := svc.IsBlockedBy(context.Background(), "uid-a", "uid-b")
	if err != nil {
		t.Fatalf("IsBlockedBy() error = %v", err)
	}
	if blocked {
		t.Error("expected false: overflow does not mean blocked, only that the fallback must be consulted")
	}
}

// TestFlagGuard_DisabledRejectsEveryRPC: every GraphService RPC returns FEATURE_DISABLED
// without touching the repo when the flag is off for the caller.
func TestFlagGuard_DisabledRejectsEveryRPC(t *testing.T) {
	repo := newFakeRepo()
	svc := newTestServiceWithRepo(repo, false)
	ctx := context.Background()

	assertDisabled := func(t *testing.T, err error) {
		t.Helper()
		assertAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED)
	}

	_, err := svc.Follow(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.Unfollow(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.Block(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.Unblock(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.Mute(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.Unmute(ctx, "uid-1", "k", "uid-2")
	assertDisabled(t, err)
	_, err = svc.GetRelationships(ctx, "uid-1", []string{"uid-2"})
	assertDisabled(t, err)
	_, err = svc.ListFollowers(ctx, "uid-1", "uid-2", 20, "")
	assertDisabled(t, err)
	_, err = svc.ListFollowing(ctx, "uid-1", "uid-2", 20, "")
	assertDisabled(t, err)
	_, err = svc.ListBlockedUsers(ctx, "uid-1", 20, "")
	assertDisabled(t, err)
	_, err = svc.ListMutedUsers(ctx, "uid-1", 20, "")
	assertDisabled(t, err)

	if repo.calls != 0 {
		t.Errorf("repo calls = %d, want 0 (the flag guard runs before any Firestore access)", repo.calls)
	}
}

// TestFlagGuard_EnabledPassesThrough uses GetRelationships (still Unimplemented pending) so it only
// exercises the guard itself, not a fully-wired RPC's own dependencies (e.g. Follow needs identity.Directory).
func TestFlagGuard_EnabledPassesThrough(t *testing.T) {
	repo := newFakeRepo()
	svc := newTestServiceWithRepo(repo, true)
	_, err := svc.GetRelationships(context.Background(), "uid-1", []string{"uid-2"})
	var ae *apierr.Error
	if errors.As(err, &ae) && ae.Reason == commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED {
		t.Fatalf("expected the flag-enabled caller to pass the guard, got FEATURE_DISABLED")
	}
}

func (f *fakeRepo) PurgeUser(_ context.Context, _ string, cp Checkpoint) (Checkpoint, bool, error) {
	f.lastPurgeCP = cp
	return f.purgeNext, f.purgeDone, f.purgeErr
}

// FollowEdgeExists answers from f.followEdges and counts the call: one call is one Firestore read.
func (f *fakeRepo) FollowEdgeExists(_ context.Context, followerUID, followeeUID string) (bool, error) {
	f.edgeExistsCalls++
	if f.edgeExistsErr != nil {
		return false, f.edgeExistsErr
	}
	return f.followEdges[edgeKey{followerUID, followeeUID}], nil
}

// TestIsFollowing: answered from the viewer's own snapshot, one read cold and none after.
func TestIsFollowing(t *testing.T) {
	repo := newFakeRepo()
	repo.snapshots["uid-a"] = Snapshot{Following: map[string]bool{"uid-b": true}}
	svc := newTestServiceWithRepo(repo, true)
	ctx := context.Background()
	for target, want := range map[string]bool{"uid-b": true, "uid-c": false} {
		got, err := svc.IsFollowing(ctx, "uid-a", target)
		if err != nil || got != want {
			t.Errorf("IsFollowing(%s) = %v, %v, want %v", target, got, err, want)
		}
	}
	if repo.calls != 1 {
		t.Errorf("calls = %d, want 1 (the second answer is a cache hit)", repo.calls)
	}
	repo.err = errors.New("boom")
	if _, err := svc.IsFollowing(ctx, "uid-z", "uid-b"); err == nil {
		t.Error("a snapshot failure must surface")
	}
}

// SearchHandles satisfies identity.Directory; this fake never serves handle-prefix search.
func (f *fakeDirectory) SearchHandles(context.Context, string, int) ([]identity.Profile, error) {
	return nil, nil
}
