package communities

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// makePrivate turns the seeded community private (fixture.seed always writes PUBLIC).
func (f *fixture) makePrivate(cid string) {
	c := f.repo.docs[cid]
	c.Visibility = VisibilityPrivate
	f.repo.docs[cid] = c
}

// TestCreateCommunity_Visibility: UNSPECIFIED and PUBLIC store PUBLIC; PRIVATE needs COMMUNITY_PRIVATE (else FEATURE_DISABLED
// private_communities) and changes the request hash; an unknown value is VALIDATION "visibility". The refusals touch no repo.
func TestCreateCommunity_Visibility(t *testing.T) {
	ctx := context.Background()
	for _, v := range []string{"", VisibilityPublic} {
		f := newFixture(ownerUID)
		in := createIn(goodKey)
		in.Visibility = v
		if _, err := f.svc.CreateCommunity(ctx, ownerUID, in); err != nil {
			t.Fatal(err)
		}
		p := f.repo.creates[0]
		if p.Visibility != VisibilityPublic || p.RequestHash != createHash(p.Name, p.Description, p.Rules, p.Category, "") {
			t.Errorf("visibility %q: params %q hash %q, want PUBLIC with the pre-6c hash", v, p.Visibility, p.RequestHash)
		}
	}
	t.Run("private while COMMUNITY_PRIVATE is off", func(t *testing.T) {
		f := newFixture(ownerUID)
		in := createIn(goodKey)
		in.Visibility = VisibilityPrivate
		_, err := f.svc.CreateCommunity(ctx, ownerUID, in)
		wantAPIErr(t, err, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_FEATURE_DISABLED, map[string]string{"feature": "private_communities"})
		if len(f.repo.creates) != 0 {
			t.Error("the repository ran")
		}
	})
	t.Run("private while COMMUNITY_PRIVATE is on", func(t *testing.T) {
		f := newFixture(ownerUID)
		f.svc.d.Creation.Private = true
		in := createIn(goodKey)
		in.Visibility = VisibilityPrivate
		if _, err := f.svc.CreateCommunity(ctx, ownerUID, in); err != nil {
			t.Fatal(err)
		}
		p := f.repo.creates[0]
		if p.Visibility != VisibilityPrivate || p.RequestHash == createHash(p.Name, p.Description, p.Rules, p.Category, "") {
			t.Errorf("params %q hash %q, want PRIVATE with its own hash", p.Visibility, p.RequestHash)
		}
	})
	t.Run("unknown value", func(t *testing.T) {
		f := newFixture(ownerUID)
		f.svc.d.Creation.Private = true
		in := createIn(goodKey)
		in.Visibility = "unknown"
		_, err := f.svc.CreateCommunity(ctx, ownerUID, in)
		wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "visibility"})
		if len(f.repo.creates) != 0 {
			t.Error("the repository ran")
		}
	})
}

func TestVisibilityWire(t *testing.T) {
	for v, want := range map[communitiesv1.CommunityVisibility]string{
		communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_UNSPECIFIED: "",
		communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC:      VisibilityPublic,
		communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PRIVATE:     VisibilityPrivate,
		communitiesv1.CommunityVisibility(99):                              "unknown",
	} {
		if got := visibilityFromProto(v); got != want {
			t.Errorf("visibilityFromProto(%v) = %q, want %q", v, got, want)
		}
	}
	if visibilityToProto(VisibilityPrivate) != communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PRIVATE ||
		visibilityToProto(VisibilityPublic) != communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC ||
		visibilityToProto("") != communitiesv1.CommunityVisibility_COMMUNITY_VISIBILITY_PUBLIC {
		t.Error("visibilityToProto")
	}
}

// joinEvents records JoinRequested calls on top of fakeEvents.
type joinEvents struct {
	fakeEvents
	requests []JoinRequestEvent
}

func (e *joinEvents) JoinRequested(_ context.Context, ev JoinRequestEvent) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.requests = append(e.requests, ev)
}

// TestJoin_PrivateAsks: a join of a private community is a request (JoinParams.Private), answers viewer_role REQUESTED with the member
// count unchanged, and tells the owner and the moderators once; an existing request (Unchanged) tells nobody.
func TestJoin_PrivateAsks(t *testing.T) {
	f := joinFixture(t)
	f.makePrivate(testCID)
	ev := &joinEvents{}
	f.svc.d.Events = ev
	f.repo.joinRes = JoinResult{Outcome: Written, State: MemberRequested}
	v, err := f.svc.JoinCommunity(context.Background(), memberUID, in(testCID))
	if err != nil {
		t.Fatal(err)
	}
	if len(f.repo.joins) != 1 || !f.repo.joins[0].Private {
		t.Fatalf("joins = %+v, want one private join", f.repo.joins)
	}
	if v.Role != RoleRequested || v.Community.MemberCount != 4 {
		t.Errorf("role %v count %d, want REQUESTED and 4", v.Role, v.Community.MemberCount)
	}
	if roleToProto(v.Role) != communitiesv1.CommunityRole_COMMUNITY_ROLE_REQUESTED {
		t.Error("REQUESTED is not on the wire")
	}
	want := JoinRequestEvent{CommunityID: testCID, Requester: memberUID, Moderators: []string{ownerUID, modUID}, At: testNow}
	if len(ev.requests) != 1 || ev.requests[0].CommunityID != want.CommunityID || ev.requests[0].Requester != want.Requester ||
		!slices.Equal(ev.requests[0].Moderators, want.Moderators) || !ev.requests[0].At.Equal(want.At) {
		t.Fatalf("events = %+v, want [%+v]", ev.requests, want)
	}
	if st, _ := f.svc.MemberState(context.Background(), testCID, memberUID); st != MemberRequested {
		t.Errorf("cached state = %q, want REQUESTED", st)
	}
	f.repo.joinRes = JoinResult{Outcome: Unchanged, State: MemberRequested}
	if v, err = f.svc.JoinCommunity(context.Background(), memberUID, in(testCID)); err != nil || v.Role != RoleRequested {
		t.Fatalf("again: %v, %v", v.Role, err)
	}
	if len(ev.requests) != 1 {
		t.Error("an existing request notified again")
	}
	// a public join is never a request
	g := joinFixture(t)
	g.repo.joinRes = JoinResult{Outcome: Written, State: MemberJoined}
	if _, err := g.svc.JoinCommunity(context.Background(), memberUID, in(testCID)); err != nil || g.repo.joins[0].Private {
		t.Errorf("public join: %+v, %v", g.repo.joins, err)
	}
}

// TestJoin_RequestCaps: the repository's request refusals map to LIMIT_REACHED with their limit names; a recent decline carries
// retry_after (rounded to the second, at least one).
func TestJoin_RequestCaps(t *testing.T) {
	for err, limit := range map[error]string{ErrPendingCap: LimitPendingRequests, ErrRequestCap: LimitJoinRequests} {
		f := joinFixture(t)
		f.makePrivate(testCID)
		f.repo.joinErr = err
		_, got := f.svc.JoinCommunity(context.Background(), memberUID, in(testCID))
		wantAPIErr(t, got, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, map[string]string{"limit": limit})
	}
	f := joinFixture(t)
	f.makePrivate(testCID)
	f.repo.joinErr = &DeclinedRecentlyError{Until: testNow.Add(90 * time.Minute)}
	_, got := f.svc.JoinCommunity(context.Background(), memberUID, in(testCID))
	wantAPIErr(t, got, connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_LIMIT_REACHED, map[string]string{"limit": LimitJoinDeclined})
	var ae *apierr.Error
	if !errors.As(got, &ae) || ae.RetryAfter != 90*time.Minute {
		t.Errorf("retry after = %v, want 90m", ae)
	}
}

// TestLeave_WithdrawsRequest: Leave of a pending request keeps the member count and answers NONE.
func TestLeave_WithdrawsRequest(t *testing.T) {
	f := joinFixture(t)
	f.makePrivate(testCID)
	f.repo.leaveRes = LeaveResult{Outcome: Written, State: MemberNone, Withdrew: true}
	v, err := f.svc.LeaveCommunity(context.Background(), memberUID, in(testCID))
	if err != nil || v.Role != RoleNone || v.Community.MemberCount != 4 {
		t.Fatalf("withdraw: role %v count %d, %v", v.Role, v.Community.MemberCount, err)
	}
}

// TestPendingRequestCount_OnlyForModerators: pending_request_count is shown to the owner and moderators of a private community only.
func TestPendingRequestCount_OnlyForModerators(t *testing.T) {
	c := Community{ID: testCID, OwnerID: ownerUID, ModeratorIDs: []string{modUID}, Visibility: VisibilityPrivate, PendingRequests: 7}
	for role, want := range map[Role]int64{RoleOwner: 7, RoleModerator: 7, RoleMember: 0, RoleRequested: 0, RoleNone: 0} {
		if got := toProtoCommunity(View{Community: c, Role: role}).GetPendingRequestCount(); got != want {
			t.Errorf("role %v: %d, want %d", role, got, want)
		}
	}
	c.Visibility = VisibilityPublic
	if toProtoCommunity(View{Community: c, Role: RoleOwner}).GetPendingRequestCount() != 0 {
		t.Error("a public community shows a pending count")
	}
}

// TestViewerRole_Requested: the directory and search read a pending request from memberships.requested.
func TestViewerRole_Requested(t *testing.T) {
	c := Community{ID: testCID, OwnerID: ownerUID}
	if got := viewerRole(c, memberUID, nil, nil, map[string]bool{testCID: true}); got != RoleRequested {
		t.Errorf("role = %v, want REQUESTED", got)
	}
	if got := viewerRole(c, memberUID, map[string]bool{testCID: true}, nil, map[string]bool{testCID: true}); got != RoleMember {
		t.Errorf("joined and requested = %v, want MEMBER", got)
	}
}

// TestPrivateMembers_ReadGate: a private community's member page and member search answer its members (owner, moderators
// and JOINED members) only; an outsider and a banned user get FORBIDDEN private_community.
func TestPrivateMembers_ReadGate(t *testing.T) {
	ctx := context.Background()
	tests := []struct {
		uid  string
		ok   bool
		note string
	}{
		{ownerUID, true, "owner"},
		{modUID, true, "moderator"},
		{"a", true, "joined member"},
		{"viewer", false, "outsider"},
		{"x", false, "banned"},
	}
	for _, tt := range tests {
		t.Run(tt.note, func(t *testing.T) {
			f := membersFixture()
			f.makePrivate(testCID)
			f.repo.members[testCID+"|a"] = MemberJoined
			f.repo.members[testCID+"|x"] = MemberBanned
			_, err := f.svc.ListCommunityMembers(ctx, tt.uid, MembersInput{CommunityID: testCID})
			if tt.ok && err != nil {
				t.Fatalf("ListCommunityMembers: %v", err)
			}
			if !tt.ok {
				wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "private_community"})
			}
		})
	}
	t.Run("member search", func(t *testing.T) {
		f, px := searchFixture(t)
		f.makePrivate(testCID)
		_, err := f.svc.SearchCommunityMembers(ctx, "viewer", SearchInput{CommunityID: testCID, Prefix: "al"})
		wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "private_community"})
		if len(px.calls) != 0 {
			t.Error("handle lookup ran for a refused caller")
		}
		if _, err := f.svc.SearchCommunityMembers(ctx, ownerUID, SearchInput{CommunityID: testCID, Prefix: "al"}); err != nil {
			t.Errorf("owner: %v", err)
		}
	})
	t.Run("a public community reads no member doc", func(t *testing.T) {
		f := membersFixture()
		before := f.repo.memberGet
		if _, err := f.svc.ListCommunityMembers(ctx, "viewer", MembersInput{CommunityID: testCID}); err != nil {
			t.Fatal(err)
		}
		if f.repo.memberGet != before {
			t.Errorf("member reads = %d, want none", f.repo.memberGet-before)
		}
	})
}

// TestPostGate_AdmitReportsPrivate: the posting gate tells posts whether the community is private.
func TestPostGate_AdmitReportsPrivate(t *testing.T) {
	f := joinFixture(t)
	g := NewPostGate(f.svc, &gateMembers{}, nil)
	if _, private, err := g.Admit(context.Background(), testCID); err != nil || private {
		t.Fatalf("public: private=%v err=%v", private, err)
	}
	f = joinFixture(t)
	f.makePrivate(testCID)
	g = NewPostGate(f.svc, &gateMembers{}, nil)
	if _, private, err := g.Admit(context.Background(), testCID); err != nil || !private {
		t.Fatalf("private: private=%v err=%v", private, err)
	}
}

// TestListCommunityMembers_RequestedPage: the REQUESTED page is for the owner and moderators (FORBIDDEN not_moderator otherwise, before
// any query), uses the requested query, and its rows have role REQUESTED.
func TestListCommunityMembers_RequestedPage(t *testing.T) {
	for _, uid := range []string{"viewer", nobodyUID} {
		f := membersFixture()
		_, err := f.svc.ListCommunityMembers(context.Background(), uid, MembersInput{CommunityID: testCID, Filter: FilterRequested})
		wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "not_moderator"})
		if len(f.repo.lst.memberQs) != 0 {
			t.Errorf("%s: the query ran", uid)
		}
	}
	f := membersFixture()
	page, err := f.svc.ListCommunityMembers(context.Background(), modUID, MembersInput{CommunityID: testCID, Filter: FilterRequested})
	if err != nil {
		t.Fatal(err)
	}
	if len(f.repo.lst.memberQs) != 1 || !f.repo.lst.memberQs[0].Requested || f.repo.lst.memberQs[0].Banned {
		t.Fatalf("queries = %+v, want one requested query", f.repo.lst.memberQs)
	}
	for _, it := range page.Items {
		if it.Role != RoleRequested {
			t.Errorf("row role = %v, want REQUESTED", it.Role)
		}
	}
	if FilterRequested.String() != "requested" {
		t.Error("filter name")
	}
}
