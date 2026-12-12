package communities

import (
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/flags"
)

func TestServer_ListCommunities(t *testing.T) {
	a, b := sampleView(), sampleView()
	b.Community.ID, b.Role = otherCID, RoleMember
	svc := &fakeService{dirViews: []View{a, b}, dirNext: "next"}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.ListCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunitiesRequest{PageSize: 3, PageToken: "t0"}))
	if err != nil {
		t.Fatal(err)
	}
	m := resp.Msg
	if len(m.GetCommunities()) != 2 || m.GetCommunities()[1].GetCommunityId() != otherCID ||
		m.GetCommunities()[1].GetViewerRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_MEMBER || m.GetNextPageToken() != "next" || svc.gotUser != "u1" {
		t.Errorf("response = %v by %q", m, svc.gotUser)
	}
	if in := svc.dirIn[0]; in.Sort != SortTop || in.PageToken != "t0" {
		t.Errorf("service got %+v", in)
	}
}

func TestServer_ListCommunities_Sort(t *testing.T) {
	svc := &fakeService{}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	for sort, want := range map[communitiesv1.CommunityDirectorySort]DirectorySort{
		communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_UNSPECIFIED: SortTop,
		communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_TOP:         SortTop,
		communitiesv1.CommunityDirectorySort_COMMUNITY_DIRECTORY_SORT_NEW:         SortNew,
	} {
		if _, err := s.ListCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunitiesRequest{Sort: sort})); err != nil {
			t.Fatal(err)
		}
		if got := svc.dirIn[len(svc.dirIn)-1].Sort; got != want {
			t.Errorf("%v => %v, want %v", sort, got, want)
		}
	}
	calls := svc.dirCalls
	_, err := s.ListCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunitiesRequest{Sort: 99}))
	wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "sort"})
	if svc.dirCalls != calls {
		t.Error("an unknown sort reached the service")
	}
}

func TestServer_ListCommunityMembers(t *testing.T) {
	since := time.Now().Truncate(time.Second)
	svc := &fakeService{members: MembersPage{NextPageToken: "tok", Items: []MemberItem{
		{Profile: profile("a", identity.AccountStatusActive), Since: since, Role: RoleModerator},
		{Profile: profile("b", identity.AccountStatusActive), Since: since, Role: RoleBanned},
	}}}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	resp, err := s.ListCommunityMembers(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunityMembersRequest{
		CommunityId: testCID, Filter: communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_BANNED, PageSize: 9, PageToken: "t0",
	}))
	if err != nil {
		t.Fatal(err)
	}
	in := svc.membersIn[0]
	if in.CommunityID != testCID || in.Filter != FilterBanned || in.PageSize != 9 || in.PageToken != "t0" {
		t.Errorf("service got %+v", in)
	}
	m := resp.Msg
	if len(m.GetMembers()) != 2 || m.GetNextPageToken() != "tok" || m.GetMembers()[0].GetUser().GetUser().GetUserId() != "a" ||
		m.GetMembers()[0].GetRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_MODERATOR || !m.GetMembers()[1].GetUser().GetSince().AsTime().Equal(since) ||
		m.GetMembers()[1].GetRole() != communitiesv1.CommunityRole_COMMUNITY_ROLE_BANNED {
		t.Errorf("response = %v", m)
	}
	for _, f := range []communitiesv1.CommunityMemberFilter{communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_UNSPECIFIED, communitiesv1.CommunityMemberFilter_COMMUNITY_MEMBER_FILTER_JOINED} {
		if _, err := s.ListCommunityMembers(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunityMembersRequest{Filter: f})); err != nil {
			t.Fatal(err)
		}
		if svc.membersIn[len(svc.membersIn)-1].Filter != FilterJoined {
			t.Errorf("filter %v did not map to JOINED", f)
		}
	}
}

func TestServer_CategoryMapping(t *testing.T) {
	for c, wire := range categoryWire {
		if categoryFromProto(wire) != c || categoryToProto(c) != wire {
			t.Errorf("%q <-> %v does not round-trip", c, wire)
		}
	}
	if len(categoryWire) != len(Categories) {
		t.Errorf("%d wire categories, %d Categories", len(categoryWire), len(Categories))
	}
	if categoryFromProto(communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_UNSPECIFIED) != "" ||
		categoryToProto("") != communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_UNSPECIFIED {
		t.Error("UNSPECIFIED is not none")
	}
	if categoryFromProto(99).Valid() {
		t.Error("an unknown wire value is Valid")
	}

	svc := &fakeService{}
	s := NewServer(flags.NewRegistry(flags.Spec{Name: FlagName, Mode: flags.On}), svc)
	if _, err := s.ListCommunities(authedCtx("u1"), connect.NewRequest(&communitiesv1.ListCommunitiesRequest{
		Category: communitiesv1.CommunityCategory_COMMUNITY_CATEGORY_FOOD,
	})); err != nil {
		t.Fatal(err)
	}
	if got := svc.dirIn[0].Category; got != CategoryFood {
		t.Errorf("list category = %q", got)
	}
}
