package communities

import (
	"context"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	communitiesv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/communities/v1"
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

// TestJoin_PrivateIsRefused: until join requests ship, nobody joins a private community; nothing is written.
func TestJoin_PrivateIsRefused(t *testing.T) {
	f := joinFixture(t)
	f.makePrivate(testCID)
	_, err := f.svc.JoinCommunity(context.Background(), memberUID, in(testCID))
	wantAPIErr(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, map[string]string{"reason": "private_community"})
	if len(f.repo.joins) != 0 {
		t.Error("the transaction ran")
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
