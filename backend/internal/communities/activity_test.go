package communities

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// fakeActivity answers fixed numbers by community and records what it was asked.
type fakeActivity struct {
	mu       sync.Mutex
	posts    map[string]int
	plans    map[string]int
	noPlans  bool
	err      error
	postAsks map[string]string
	planAsks []string
	window   time.Duration
}

func (f *fakeActivity) NewPosts(_ context.Context, cid, after string, _ int) (int, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.postAsks == nil {
		f.postAsks = map[string]string{}
	}
	f.postAsks[cid] = after
	return f.posts[cid], f.err
}

func (f *fakeActivity) PlansFor(string) bool { return !f.noPlans }

func (f *fakeActivity) ComingPlans(_ context.Context, cid string, from, before time.Time, _ int) (int, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.planAsks = append(f.planAsks, cid)
	f.window = before.Sub(from)
	return f.plans[cid], f.err
}

func activityViews() []View {
	at := func(id, visibility string, status Status, role Role) View {
		return View{Community: Community{ID: id, Visibility: visibility, Status: status}, Role: role}
	}
	return []View{
		at("in", VisibilityPrivate, StatusActive, RoleMember),
		at("public", "", StatusActive, RoleNone),
		at("private", VisibilityPrivate, StatusActive, RoleRequested),
		at("archived", "", StatusArchived, RoleOwner),
	}
}

func TestWithActivity_WhoIsToldWhat(t *testing.T) {
	f := newFixture()
	src := &fakeActivity{
		posts: map[string]int{"in": 6, "public": 9, "private": 9, "archived": 9},
		plans: map[string]int{"in": 2, "public": 4, "private": 5, "archived": 6},
	}
	f.svc.d.Activity = src
	views := activityViews()
	seen := map[string]string{"in": testPost, "public": testPost, "private": testPost, "archived": testPost}
	f.svc.WithActivity(context.Background(), memberUID, views, seen)
	want := map[string]Activity{
		"in":      {NewPosts: 6, PlansThisWeek: 2},
		"public":  {PlansThisWeek: 4}, // not a member: no feed they have seen
		"private": {},                 // a stranger learns nothing, a request waiting included
	}
	for _, v := range views {
		if v.Activity != want[v.Community.ID] {
			t.Errorf("%s = %+v, want %+v", v.Community.ID, v.Activity, want[v.Community.ID])
		}
	}
	if len(src.postAsks) != 1 || src.postAsks["in"] != testPost || src.window != PlansWindow {
		t.Errorf("asked for posts %v, plans over %v", src.postAsks, src.window)
	}

	// The plans are read once per 5 minutes, whoever asks; the posts each time.
	asked := len(src.planAsks)
	f.svc.WithActivity(context.Background(), ownerUID, activityViews(), nil)
	if len(src.planAsks) != asked {
		t.Errorf("plans were read again: %v", src.planAsks)
	}
}

func TestWithActivity_NothingToSay(t *testing.T) {
	run := func(src ActivitySource, seen map[string]string) Activity {
		f := newFixture()
		f.svc.d.Activity = src
		views := activityViews()[:1]
		f.svc.WithActivity(context.Background(), memberUID, views, seen)
		return views[0].Activity
	}
	good := map[string]string{"in": testPost}
	counts := func() *fakeActivity {
		return &fakeActivity{posts: map[string]int{"in": 6}, plans: map[string]int{"in": 2}}
	}
	if got := run(nil, good); got != (Activity{}) {
		t.Errorf("not wired = %+v", got)
	}
	src := counts()
	src.noPlans = true
	if got := run(src, good); got != (Activity{NewPosts: 6}) || len(src.planAsks) != 0 {
		t.Errorf("no plans for this caller = %+v after %v", got, src.planAsks)
	}
	src = counts()
	if got := run(src, map[string]string{"in": "../x"}); got.NewPosts != 0 || len(src.postAsks) != 0 {
		t.Errorf("a malformed post id = %+v, asked %v", got, src.postAsks)
	}
	src = &fakeActivity{err: errors.New("down")}
	if got := run(src, good); got != (Activity{}) {
		t.Errorf("a failing count = %+v, want zeros", got)
	}
}

func TestServer_IncludeActivity(t *testing.T) {
	svc := &fakeService{list: MyCommunities{Items: []View{sampleView()}}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	plain, err := s.ListMyCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListMyCommunitiesRequest{}))
	if err != nil || len(svc.seen) != 0 || plain.Msg.GetCommunities()[0].GetNewPostCount() != 0 {
		t.Fatalf("without include_activity = %v, %v, calls %v", plain, err, svc.seen)
	}
	r, err := s.ListMyCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListMyCommunitiesRequest{
		IncludeActivity: true, Seen: []*communitiesv1.CommunitySeen{{CommunityId: testCID, PostId: testPost}},
	}))
	if err != nil || svc.seen[0][testCID] != testPost {
		t.Fatalf("seen = %v, %v", svc.seen, err)
	}
	if c := r.Msg.GetCommunities()[0]; c.GetNewPostCount() != 6 || c.GetPlansThisWeek() != 2 {
		t.Errorf("community = %v", c)
	}
}
