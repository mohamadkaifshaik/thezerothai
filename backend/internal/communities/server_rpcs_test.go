package communities

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"connectrpc.com/connect"

	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

// fakeService records what the handlers pass down and answers canned values.
type fakeService struct {
	create      []CreateInput
	update      []UpdateInput
	get         []string
	view        View
	detail      Detail
	err         error
	gotUser     string
	join        []MembershipInput
	leave       []MembershipInput
	my          []string
	list        MyCommunities
	dirViews    []View
	dirNext     string
	dirIn       []DirectoryInput
	dirCalls    int
	members     MembersPage
	membersIn   []MembersInput
	searchIn    []SearchInput
	searchItems []MemberItem

	// moderation, guarded by modMu
	modMu    sync.Mutex
	hides    []PostActionInput
	restores []PostActionInput
	roles    []RoleInput
	logs     []LogInput
	roleRes  RoleResult
	logPage  LogPage
	hiddenIn []HiddenInput
	pins     []PinInput
	hidden   HiddenPostsPage
	pending  PendingPostsPage
	decides  []DecideInput
	seen     []map[string]string // WithActivity calls
}

func (s *fakeService) WithActivity(_ context.Context, _ string, views []View, seen map[string]string) {
	s.seen = append(s.seen, seen)
	for i := range views {
		views[i].Activity = Activity{NewPosts: 6, PlansThisWeek: 2}
	}
}

func (s *fakeService) JoinCommunity(_ context.Context, uid string, in MembershipInput) (View, error) {
	s.join, s.gotUser = append(s.join, in), uid
	return s.view, s.err
}

func (s *fakeService) LeaveCommunity(_ context.Context, uid string, in MembershipInput) (View, error) {
	s.leave, s.gotUser = append(s.leave, in), uid
	return s.view, s.err
}

func (s *fakeService) ListMyCommunities(_ context.Context, uid, token string) (MyCommunities, error) {
	s.my, s.gotUser = append(s.my, token), uid
	return s.list, s.err
}

func (s *fakeService) CreateCommunity(_ context.Context, uid string, in CreateInput) (View, error) {
	s.create, s.gotUser = append(s.create, in), uid
	return s.view, s.err
}

func (s *fakeService) UpdateCommunity(_ context.Context, uid string, in UpdateInput) (View, error) {
	s.update, s.gotUser = append(s.update, in), uid
	return s.view, s.err
}

func (s *fakeService) GetCommunity(_ context.Context, uid, id string) (Detail, error) {
	s.get, s.gotUser = append(s.get, id), uid
	return s.detail, s.err
}

func authedCtx(uid string) context.Context {
	return authn.WithClaims(context.Background(), authn.Claims{UID: uid})
}

func sampleView() View {
	return View{Role: RoleOwner, Community: Community{
		ID: testCID, Name: "Go", Description: "about", MemberCount: 4, Status: StatusActive, CreatedAt: testNow,
		Rules: []Rule{{Title: "Be kind", Text: "always"}},
	}}
}

// TestServer_ImplementedRPCsRunTheGateBeforeTheService: in every flag mode, a caller outside the flag never reaches the service,
// answered FEATURE_DISABLED, and a caller inside does.
func TestServer_ImplementedRPCsRunTheGateBeforeTheService(t *testing.T) {
	calls := map[string]func(*Server, context.Context) error{
		"CreateCommunity":      call((*Server).CreateCommunity),
		"UpdateCommunity":      call((*Server).UpdateCommunity),
		"GetCommunity":         call((*Server).GetCommunity),
		"JoinCommunity":        call((*Server).JoinCommunity),
		"LeaveCommunity":       call((*Server).LeaveCommunity),
		"ListMyCommunities":    call((*Server).ListMyCommunities),
		"ListCommunities":      call((*Server).ListCommunities),
		"ListCommunityMembers": call((*Server).ListCommunityMembers),
	}
	for rpc, c := range calls {
		for _, m := range flagModes() {
			t.Run(rpc+"/"+m.name, func(t *testing.T) {
				svc := &fakeService{view: sampleView()}
				s := NewServer(flags.NewRegistry(m.spec), svc)
				err := c(s, authedCtx(m.uid))
				touched := len(svc.create)+len(svc.update)+len(svc.get)+len(svc.join)+len(svc.leave)+len(svc.my)+len(svc.dirViews)+len(svc.membersIn)+svc.dirCalls > 0
				if m.wantOff {
					assertDisabled(t, err)
					if touched {
						t.Error("the service ran for a caller outside the flag")
					}
					return
				}
				if err != nil || !touched {
					t.Errorf("err = %v, touched = %v, want the service to run", err, touched)
				}
			})
		}
	}
}

func TestServer_CreateCommunity(t *testing.T) {
	svc := &fakeService{view: sampleView()}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.CreateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.CreateCommunityRequest{
		IdempotencyKey: goodKey, Name: "Go", Description: "about", Rules: []*communitiesv1.CommunityRule{{Title: "Be kind", Text: "always"}},
	}))
	if err != nil {
		t.Fatal(err)
	}
	in := svc.create[0]
	if svc.gotUser != "u1" || in.Key != goodKey || in.Name != "Go" || in.Description != "about" || len(in.Rules) != 1 || in.Rules[0].Title != "Be kind" {
		t.Errorf("service got %q %+v", svc.gotUser, in)
	}
	c := resp.Msg.GetCommunity()
	if c.GetCommunityId() != testCID || c.GetMemberCount() != 4 || c.GetStatus() != communitiesv1.CommunityStatus_COMMUNITY_STATUS_ACTIVE ||
		c.GetVisibility() != communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC || c.GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_OWNER ||
		!c.GetCreatedAt().AsTime().Equal(testNow) {
		t.Errorf("header = %v", c)
	}
	if r := resp.Msg.GetRules(); len(r) != 1 || r[0].GetTitle() != "Be kind" || r[0].GetText() != "always" {
		t.Errorf("rules = %v", r)
	}
	// the service's error comes back untouched
	svc.err = Forbidden(ReasonNotCreator)
	if _, err := s.CreateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.CreateCommunityRequest{})); !errors.Is(err, svc.err) {
		t.Errorf("err = %v", err)
	}
}

func TestServer_UpdateCommunity_RulesUnsetIsNotEmpty(t *testing.T) {
	svc := &fakeService{view: sampleView()}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	name := "New"
	for _, tt := range []struct {
		name      string
		rules     *communitiesv1.CommunityRuleList
		wantRules bool
		wantLen   int
	}{
		{"unset", nil, false, 0},
		{"set and empty removes every rule", &communitiesv1.CommunityRuleList{}, true, 0},
		{"set replaces", &communitiesv1.CommunityRuleList{Rules: []*communitiesv1.CommunityRule{{Title: "a"}, {Title: "b"}}}, true, 2},
	} {
		t.Run(tt.name, func(t *testing.T) {
			svc.update = nil
			_, err := s.UpdateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.UpdateCommunityRequest{
				IdempotencyKey: goodKey, CommunityId: testCID, Name: &name, Rules: tt.rules,
			}))
			if err != nil {
				t.Fatal(err)
			}
			in := svc.update[0]
			if (in.Rules != nil) != tt.wantRules || (in.Rules != nil && len(*in.Rules) != tt.wantLen) {
				t.Errorf("rules = %v", in.Rules)
			}
			if in.Name == nil || *in.Name != "New" || in.Description != nil || in.CommunityID != testCID {
				t.Errorf("input = %+v", in)
			}
		})
	}
}

// avatar_media_id passes through as set / "" (remove) / unset, and the stored avatar comes back on the Community.
func TestServer_UpdateCommunity_Avatar(t *testing.T) {
	v := sampleView()
	v.Community.Avatar = Avatar{MediaID: "1000000000000000001", URL: "https://cdn.test/m/a.webp", ThumbURL: "https://cdn.test/m/a_t.webp"}
	svc := &fakeService{view: v}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	set, clear := "1000000000000000001", ""
	for _, tt := range []struct {
		name string
		in   *string
	}{{"unset", nil}, {"set", &set}, {"removed", &clear}} {
		t.Run(tt.name, func(t *testing.T) {
			svc.update = nil
			resp, err := s.UpdateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.UpdateCommunityRequest{
				IdempotencyKey: goodKey, CommunityId: testCID, AvatarMediaId: tt.in,
			}))
			if err != nil {
				t.Fatal(err)
			}
			got := svc.update[0].AvatarMediaID
			if (got == nil) != (tt.in == nil) || (got != nil && *got != *tt.in) {
				t.Errorf("AvatarMediaID = %v, want %v", got, tt.in)
			}
			c := resp.Msg.GetCommunity()
			if c.GetAvatarUrl() != v.Community.Avatar.URL || c.GetAvatarThumbUrl() != v.Community.Avatar.ThumbURL {
				t.Errorf("avatar urls = %q, %q", c.GetAvatarUrl(), c.GetAvatarThumbUrl())
			}
		})
	}
}

func TestServer_GetCommunity(t *testing.T) {
	v := sampleView()
	v.Role = RoleNone
	svc := &fakeService{detail: Detail{
		View:       v,
		Owner:      &Person{Profile: identity.Profile{UserID: "o", Handle: "own", Status: identity.AccountStatusActive}, Relationship: graph.Relationship{UserID: "o", FollowState: graph.FollowStateFollowing}},
		Moderators: []Person{{Profile: identity.Profile{UserID: "m1", Handle: "mod1"}}, {Profile: identity.Profile{UserID: "m2", Handle: "mod2"}}},
	}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.GetCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.GetCommunityRequest{CommunityId: testCID}))
	if err != nil {
		t.Fatal(err)
	}
	m := resp.Msg
	if svc.get[0] != testCID || svc.gotUser != "u1" {
		t.Errorf("service got %q %q", svc.gotUser, svc.get)
	}
	if m.GetCommunity().GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_NONE || m.GetOwner().GetUser().GetHandle() != "own" ||
		m.GetOwner().GetRelationship().GetFollowState() == 0 || len(m.GetModerators()) != 2 || m.GetModerators()[1].GetUser().GetHandle() != "mod2" {
		t.Errorf("response = %v", m)
	}
	if m.GetOwner().GetSince() != nil || m.GetModerators()[0].GetSince() != nil {
		t.Error("since is set on a role holder row")
	}
	// no owner (ARCHIVED, F12): the field is unset and the moderators stay in order
	svc.detail.Owner = nil
	resp, err = s.GetCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.GetCommunityRequest{CommunityId: testCID}))
	if err != nil || resp.Msg.GetOwner() != nil || len(resp.Msg.GetModerators()) != 2 || resp.Msg.GetModerators()[0].GetUser().GetHandle() != "mod1" {
		t.Errorf("no owner: %v, %v", resp, err)
	}
}

func TestProtoMapping(t *testing.T) {
	for s, want := range map[Status]communitiesv1.CommunityStatus{
		StatusActive: communitiesv1.CommunityStatus_COMMUNITY_STATUS_ACTIVE, StatusArchived: communitiesv1.CommunityStatus_COMMUNITY_STATUS_ARCHIVED,
		StatusSuspended: communitiesv1.CommunityStatus_COMMUNITY_STATUS_SUSPENDED, "": communitiesv1.CommunityStatus_COMMUNITY_STATUS_UNSPECIFIED,
	} {
		if got := statusToProto(s); got != want {
			t.Errorf("status %q -> %v, want %v", s, got, want)
		}
	}
	for r, want := range map[Role]communitiesv1.CommunityRole{
		RoleOwner: communitiesv1.CommunityRole_COMMUNITY_ROLE_OWNER, RoleModerator: communitiesv1.CommunityRole_COMMUNITY_ROLE_MODERATOR,
		RoleMember: communitiesv1.CommunityRole_COMMUNITY_ROLE_MEMBER, RoleBanned: communitiesv1.CommunityRole_COMMUNITY_ROLE_BANNED,
		RoleNone: communitiesv1.CommunityRole_COMMUNITY_ROLE_NONE,
	} {
		if got := roleToProto(r); got != want {
			t.Errorf("role %v -> %v, want %v", r, got, want)
		}
	}
}

func TestNewWithoutCreatorsRefusesEveryone(t *testing.T) {
	_, err := New(Deps{Repo: newFakeRepo()}).CreateCommunity(context.Background(), ownerUID, CreateInput{Key: goodKey, Name: "Go"})
	wantAPIErr(t, err, connect.CodePermissionDenied, 21, map[string]string{"reason": "not_creator"})
}

func TestServer_JoinAndLeave(t *testing.T) {
	v := sampleView()
	v.Role = RoleMember
	svc := &fakeService{view: v}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	jr, err := s.JoinCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.JoinCommunityRequest{IdempotencyKey: goodKey, CommunityId: testCID}))
	if err != nil {
		t.Fatal(err)
	}
	if got := svc.join[0]; got.Key != goodKey || got.CommunityID != testCID || svc.gotUser != "u1" {
		t.Errorf("join input = %+v by %q", got, svc.gotUser)
	}
	if c := jr.Msg.GetCommunity(); c.GetCommunityId() != testCID || c.GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_MEMBER {
		t.Errorf("join response = %v", c)
	}
	v.Role = RoleNone
	svc.view = v
	lr, err := s.LeaveCommunity(authedCtx("u2"), connect.NewRequest(&communitiesv1.LeaveCommunityRequest{IdempotencyKey: goodKey, CommunityId: otherCID}))
	if err != nil {
		t.Fatal(err)
	}
	if got := svc.leave[0]; got.CommunityID != otherCID || svc.gotUser != "u2" {
		t.Errorf("leave input = %+v by %q", got, svc.gotUser)
	}
	if lr.Msg.GetCommunity().GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_NONE {
		t.Errorf("leave response = %v", lr.Msg)
	}
	svc.err = Forbidden(ReasonBanned)
	if _, err := s.JoinCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.JoinCommunityRequest{})); !errors.Is(err, svc.err) {
		t.Errorf("err = %v", err)
	}
	if _, err := s.LeaveCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.LeaveCommunityRequest{})); !errors.Is(err, svc.err) {
		t.Errorf("err = %v", err)
	}
}

func TestServer_ListMyCommunities(t *testing.T) {
	a, b := sampleView(), sampleView()
	b.Community.ID = otherCID
	b.Role = RoleMember
	svc := &fakeService{list: MyCommunities{Items: []View{a, b}, CanCreate: true}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.ListMyCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListMyCommunitiesRequest{PageSize: 3, PageToken: "x"}))
	if err != nil {
		t.Fatal(err)
	}
	if svc.my[0] != "x" || svc.gotUser != "u1" {
		t.Errorf("service got %q by %q", svc.my, svc.gotUser)
	}
	m := resp.Msg
	if !m.GetCanCreate() || len(m.GetCommunities()) != 2 || m.GetCommunities()[1].GetCommunityId() != otherCID ||
		m.GetCommunities()[0].GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_OWNER || m.GetNextPageToken() != "" {
		t.Errorf("response = %v", m)
	}
	svc.list = MyCommunities{}
	resp, err = s.ListMyCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListMyCommunitiesRequest{}))
	if err != nil || resp.Msg.GetCanCreate() || len(resp.Msg.GetCommunities()) != 0 {
		t.Errorf("empty list: %v, %v", resp, err)
	}
}

func (s *fakeService) HideCommunityPost(_ context.Context, uid string, in PostActionInput) error {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.hides, s.gotUser = append(s.hides, in), uid
	return s.err
}

func (s *fakeService) RestoreCommunityPost(_ context.Context, uid string, in PostActionInput) error {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.restores, s.gotUser = append(s.restores, in), uid
	return s.err
}

func (s *fakeService) SetMemberRole(_ context.Context, uid string, in RoleInput) (RoleResult, error) {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.roles, s.gotUser = append(s.roles, in), uid
	return s.roleRes, s.err
}

func (s *fakeService) ListModerationLog(_ context.Context, uid string, in LogInput) (LogPage, error) {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.logs, s.gotUser = append(s.logs, in), uid
	return s.logPage, s.err
}

func (s *fakeService) ListHiddenCommunityPosts(_ context.Context, uid string, in HiddenInput) (HiddenPostsPage, error) {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.hiddenIn, s.gotUser = append(s.hiddenIn, in), uid
	return s.hidden, s.err
}

func (s *fakeService) SetCommunityPin(_ context.Context, uid string, in PinInput) (View, error) {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.pins, s.gotUser = append(s.pins, in), uid
	return s.view, s.err
}

func (s *fakeService) ListPendingCommunityPosts(_ context.Context, uid string, in HiddenInput) (PendingPostsPage, error) {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.hiddenIn, s.gotUser = append(s.hiddenIn, in), uid
	return s.pending, s.err
}

func (s *fakeService) DecideCommunityPost(_ context.Context, uid string, in DecideInput) error {
	s.modMu.Lock()
	defer s.modMu.Unlock()
	s.decides, s.gotUser = append(s.decides, in), uid
	return s.err
}

func TestServer_CreateAndUpdateCategory(t *testing.T) {
	v := sampleView()
	v.Community.Category = CategoryGaming
	svc := &fakeService{view: v}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.CreateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.CreateCommunityRequest{
		IdempotencyKey: goodKey, Name: "Go", Category: communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_GAMING,
	}))
	if err != nil {
		t.Fatal(err)
	}
	if svc.create[0].Category != CategoryGaming || resp.Msg.GetCommunity().GetCategory() != communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_GAMING {
		t.Errorf("create: in %q, out %v", svc.create[0].Category, resp.Msg.GetCommunity().GetCategory())
	}
	unset := communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_UNSPECIFIED
	art := communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_ART
	for _, tt := range []struct {
		name string
		cat  *communitiesv1.CommunityCategory
		want *Category
	}{
		{"unset leaves it", nil, nil},
		{"set changes it", &art, catPtr(CategoryArt)},
		{"UNSPECIFIED reaches the service as a clear, which it refuses", &unset, catPtr("")},
	} {
		t.Run(tt.name, func(t *testing.T) {
			svc.update = nil
			if _, err := s.UpdateCommunity(authedCtx("u1"), connect.NewRequest(&communitiesv1.UpdateCommunityRequest{
				IdempotencyKey: goodKey, CommunityId: testCID, Category: tt.cat,
			})); err != nil {
				t.Fatal(err)
			}
			got := svc.update[0].Category
			if (got == nil) != (tt.want == nil) || (got != nil && *got != *tt.want) {
				t.Errorf("category = %v, want %v", got, tt.want)
			}
		})
	}
}

func TestServer_ListHiddenCommunityPostsMapsRows(t *testing.T) {
	at := time.Date(2026, 12, 12, 9, 0, 0, 0, time.UTC)
	svc := &fakeService{hidden: HiddenPostsPage{Items: []HiddenItem{
		{HiddenRow: HiddenRow{PostID: "0000000000000000901", HiddenAt: at}, HiddenBy: &identity.Profile{UserID: "m1"}, Reason: "Off topic"},
		{HiddenRow: HiddenRow{PostID: "0000000000000000902", Reply: true}, ByDeleted: true},
	}, NextPageToken: "tok"}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.ListHiddenCommunityPosts(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListHiddenCommunityPostsRequest{
		CommunityId: testCID, PageSize: 5, PageToken: "p",
	}))
	if err != nil {
		t.Fatal(err)
	}
	got := resp.Msg.GetPosts()
	if len(got) != 2 || got[0].GetPostId() != "0000000000000000901" || !got[0].GetHiddenAt().AsTime().Equal(at) || got[0].GetIsReply() ||
		got[0].GetHiddenBy().GetUserId() != "m1" || got[0].GetReason() != "Off topic" || got[1].GetHiddenBy() != nil || !got[1].GetHiddenByDeleted() ||
		!got[1].GetIsReply() || got[1].GetHiddenAt() != nil || resp.Msg.GetNextPageToken() != "tok" {
		t.Errorf("response = %v", resp.Msg)
	}
	if in := svc.hiddenIn[0]; in != (HiddenInput{CommunityID: testCID, PageSize: 5, PageToken: "p"}) || svc.gotUser != "u1" {
		t.Errorf("input = %+v uid=%s", in, svc.gotUser)
	}
}

// TestServer_PostApprovalMapping: a set post_approval reaches the service; UNSPECIFIED leaves it unchanged; an unknown wire value
// reaches it as unknown (VALIDATION there); the stored setting goes back on the Community message.
func TestServer_PostApprovalMapping(t *testing.T) {
	v := sampleView()
	v.Community.PostApproval = PostApprovalNewMembers
	svc := &fakeService{view: v}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	for _, tt := range []struct {
		wire communitiesv1.CommunityPostApproval
		want *PostApproval
	}{
		{communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_UNSPECIFIED, nil},
		{communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_OFF, approvalPtr(PostApprovalOff)},
		{communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_ALL, approvalPtr(PostApprovalAll)},
		{communitiesv1.CommunityPostApproval(99), approvalPtr(postApprovalUnknown)},
	} {
		svc.update = nil
		resp, err := s.UpdateCommunity(authedCtx(ownerUID), connect.NewRequest(&communitiesv1.UpdateCommunityRequest{
			IdempotencyKey: goodKey, CommunityId: testCID, PostApproval: tt.wire,
		}))
		if err != nil {
			t.Fatal(err)
		}
		got := svc.update[0].PostApproval
		if (got == nil) != (tt.want == nil) || (got != nil && *got != *tt.want) {
			t.Errorf("wire %v: service got %v, want %v", tt.wire, got, tt.want)
		}
		if resp.Msg.GetCommunity().GetPostApproval() != communitiesv1.CommunityPostApproval_COMMUNITY_POST_APPROVAL_NEW_MEMBERS {
			t.Errorf("community post_approval = %v", resp.Msg.GetCommunity().GetPostApproval())
		}
	}
}
