package graph

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"testing"
	"time"

	graphv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/graph/v1"
)

// fakeCommon answers from its maps and records who it was asked about.
type fakeCommon struct {
	plans, hosting map[string]CommonPlan
	communities    map[string]CommonCommunity
	err            error
	peers, hosts   []string
}

func (f *fakeCommon) PlansWith(_ context.Context, _ string, peers []string) (map[string]CommonPlan, error) {
	f.peers = slices.Clone(peers)
	return f.plans, f.err
}

func (f *fakeCommon) HostingSoon(_ context.Context, _ string, hosts []string) (map[string]CommonPlan, error) {
	f.hosts = slices.Clone(hosts)
	return f.hosting, nil
}

func (f *fakeCommon) CommunitiesWith(context.Context, string, []string) (map[string]CommonCommunity, error) {
	return f.communities, nil
}

// commonFixture: uid-1 follows f000..f004 (f004 newest); f000, f002 and f004 follow uid-t; p1 to p3 are ACTIVE too.
func commonFixture(src CommonSource) (*service, *fakeRepo, *fakeDirectory) {
	repo, dir := mutualsFixture(5, func(i int) bool { return i%2 == 0 })
	snap := repo.snapshots["uid-1"]
	snap.RecentFollowing = []string{"f004", "f003", "f002", "f001", "f000"}
	repo.snapshots["uid-1"] = snap
	for _, uid := range []string{"p1", "p2", "p3"} {
		dir.profiles[uid] = activeProfile(uid, time.Now())
	}
	svc := newTestServiceWithDirectory(repo, dir, Deps{CursorKey: []byte("k")})
	if src != nil {
		svc.SetCommonSource(src)
	}
	return svc, repo, dir
}

func groundOf(t *testing.T, svc *service, hosting bool, uids ...string) []CommonGround {
	t.Helper()
	rows, err := svc.ListCommonGround(context.Background(), "uid-1", uids, hosting)
	if err != nil {
		t.Fatal(err)
	}
	return rows
}

func followedBy(r CommonGround) string {
	var out []string
	for _, p := range r.FollowedBy {
		out = append(out, p.UserID)
	}
	return fmt.Sprint(out)
}

func TestListCommonGround_EachPart(t *testing.T) {
	walk := CommonPlan{BeaconID: "1", Title: "Walk"}
	src := &fakeCommon{
		plans:       map[string]CommonPlan{"p1": walk},
		communities: map[string]CommonCommunity{"p2": {ID: "2", Name: "Sketchers"}},
		hosting:     map[string]CommonPlan{"p3": walk},
	}
	svc, repo, _ := commonFixture(src)
	// f001 shares nothing: left out. The caller and a repeat are ignored.
	rows := groundOf(t, svc, true, "p3", "uid-1", "p1", "f001", "uid-t", "p2", "p1")
	var ids []string
	for _, r := range rows {
		ids = append(ids, r.UserID)
	}
	if fmt.Sprint(ids) != "[p3 p1 uid-t p2]" {
		t.Fatalf("people = %v", ids)
	}
	if rows[0].Hosting == nil || rows[1].Plan == nil || rows[1].Plan.Title != "Walk" || rows[3].Community == nil || rows[3].Community.Name != "Sketchers" {
		t.Errorf("rows = %+v", rows)
	}
	if got := followedBy(rows[2]); got != "[f004 f002 f000]" || rows[2].FollowedByCount != 3 {
		t.Errorf("followed by = %s, %d", got, rows[2].FollowedByCount)
	}
	// Only those with neither a plan nor a community cost a query: p3, f001, uid-t.
	if repo.amongCalls != 3 {
		t.Errorf("follower queries = %d, want 3", repo.amongCalls)
	}
	if fmt.Sprint(src.peers) != "[p3 p1 f001 uid-t p2]" {
		t.Errorf("asked about %v", src.peers)
	}
}

func TestListCommonGround_HostingOnlyWhenAsked(t *testing.T) {
	src := &fakeCommon{hosting: map[string]CommonPlan{"p3": {BeaconID: "1"}}}
	svc, _, _ := commonFixture(src)
	if rows := groundOf(t, svc, false, "p3"); len(rows) != 0 || src.hosts != nil {
		t.Errorf("rows = %+v, hosts asked = %v", rows, src.hosts)
	}
}

func TestListCommonGround_OnePersonAlwaysGetsTheirFollowers(t *testing.T) {
	src := &fakeCommon{plans: map[string]CommonPlan{"uid-t": {BeaconID: "1"}}}
	svc, repo, dir := commonFixture(src)
	for i := range 6 { // six more of the caller's follows, newest first
		uid := fmt.Sprintf("n%d", i)
		dir.profiles[uid] = activeProfile(uid, time.Now())
		repo.edges = append(repo.edges, Edge{FollowerID: uid, FolloweeID: "uid-t"})
		snap := repo.snapshots["uid-1"]
		snap.RecentFollowing = append([]string{uid}, snap.RecentFollowing...)
		repo.snapshots["uid-1"] = snap
	}
	rows := groundOf(t, svc, false, "uid-t")
	if len(rows) != 1 || rows[0].Plan == nil || followedBy(rows[0]) != "[n5 n4 n3]" || rows[0].FollowedByCount != 9 {
		t.Fatalf("rows = %+v", rows)
	}
}

func TestListCommonGround_LeavesOutWhoTheCallerCannotOpen(t *testing.T) {
	everyone := map[string]CommonPlan{}
	for _, uid := range []string{"p1", "p2", "p3", "gone"} {
		everyone[uid] = CommonPlan{BeaconID: "1"}
	}
	src := &fakeCommon{plans: everyone}
	svc, repo, _ := commonFixture(src)
	snap := repo.snapshots["uid-1"]
	snap.Blocked, snap.BlockedBy = map[string]bool{"p1": true}, map[string]bool{"p2": true}
	repo.snapshots["uid-1"] = snap
	rows := groundOf(t, svc, false, "p1", "p2", "p3", "gone")
	if len(rows) != 1 || rows[0].UserID != "p3" || fmt.Sprint(src.peers) != "[p3]" {
		t.Errorf("rows = %+v, asked about %v", rows, src.peers)
	}
}

func TestListCommonGround_FollowerWhoBlockedTheCallerIsNotNamed(t *testing.T) {
	svc, repo, _ := commonFixture(nil)
	snap := repo.snapshots["uid-1"]
	snap.BlockedBy = map[string]bool{"f004": true}
	repo.snapshots["uid-1"] = snap
	rows := groundOf(t, svc, false, "uid-t")
	if len(rows) != 1 || followedBy(rows[0]) != "[f002 f000]" || rows[0].FollowedByCount != 2 {
		t.Errorf("rows = %+v", rows)
	}
}

func TestListCommonGround_AFailedPartIsLeftOut(t *testing.T) {
	src := &fakeCommon{err: errors.New("down"), communities: map[string]CommonCommunity{"p1": {ID: "2"}}}
	svc, repo, _ := commonFixture(src)
	rows := groundOf(t, svc, false, "p1")
	if len(rows) != 1 || rows[0].Plan != nil || rows[0].Community == nil {
		t.Errorf("rows = %+v", rows)
	}
	_ = repo
}

func TestListCommonGround_Refusals(t *testing.T) {
	svc, repo, _ := commonFixture(&fakeCommon{})
	many := make([]string, 51)
	for i := range many {
		many[i] = fmt.Sprintf("u%d", i)
	}
	for name, uids := range map[string][]string{"none": nil, "too many": many, "bad id": {"not a uid!"}} {
		if _, err := svc.ListCommonGround(context.Background(), "uid-1", uids, false); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	if repo.amongCalls != 0 {
		t.Error("a read ran")
	}
}

func TestToProtoCommonGround(t *testing.T) {
	at := time.Unix(1700000000, 0)
	got := toProtoCommonGround(CommonGround{
		UserID: "p1", Plan: &CommonPlan{BeaconID: "1", Title: "Walk", StartAt: at, Asked: true},
		Community: &CommonCommunity{ID: "2", Name: "Sketchers"}, FollowedByCount: 4,
		FollowedBy: nil,
	})
	want := &graphv1.CommonGround{UserId: "p1"}
	if got.GetUserId() != want.GetUserId() || got.GetPlan().GetTitle() != "Walk" || !got.GetPlan().GetAsked() || !got.GetPlan().GetStartAt().AsTime().Equal(at) ||
		got.GetCommunity().GetCommunityId() != "2" || got.GetFollowedByCount() != 4 || got.GetHosting() != nil {
		t.Errorf("got %v", got)
	}
}
