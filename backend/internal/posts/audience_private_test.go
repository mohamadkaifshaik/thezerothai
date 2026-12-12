package posts

import (
	"context"
	"errors"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

const privateCID = "7000000000000000001"

// fakeMembers answers CommunityMembers from a set of "uid|cid" keys.
type fakeMembers struct {
	joined map[string]bool
	err    error
	calls  int
}

func (f *fakeMembers) IsMember(_ context.Context, uid, cid string) (bool, error) {
	f.calls++
	if f.err != nil {
		return false, f.err
	}
	return f.joined[uid+"|"+cid], nil
}

func privatePost(author string) *Post {
	p := post("1", author)
	p.CommunityID, p.ConversationCommunityID, p.PrivateCommunityID = privateCID, privateCID, privateCID
	return p
}

// TestAudienceDecide_PrivateCommunity: a private community's post reaches its JOINED members and its author only, on every
// surface; the caller's own Likes and Bookmarks keep a withheld row; an unwired seam fails closed; a lookup error is
// UNAVAILABLE, never "member".
func TestAudienceDecide_PrivateCommunity(t *testing.T) {
	const author, member, outsider = "uid-author", "uid-member", "uid-out"
	members := &fakeMembers{joined: map[string]bool{member + "|" + privateCID: true}}
	tests := []struct {
		name    string
		viewer  string
		surface Surface
		members CommunityMembers
		want    Verdict
	}{
		{"member, direct", member, SurfaceDirect, members, Show},
		{"member, list", member, SurfaceList, members, Show},
		{"author, not a member any more", author, SurfaceDirect, members, Show},
		{"outsider, direct", outsider, SurfaceDirect, members, NotFound},
		{"outsider, list", outsider, SurfaceList, members, Drop},
		{"outsider, own profile surface", outsider, SurfaceOwnProfile, members, NotFound},
		{"former member, own likes", outsider, SurfaceOwnList, members, Withheld},
		{"unwired seam fails closed", member, SurfaceList, nil, Drop},
		{"unwired seam still shows the author", author, SurfaceList, nil, Show},
		{"signed out", "", SurfaceDirect, members, NotFound},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			a := newAudience(nil, noBlockOverflow)
			if tt.members != nil {
				a.SetCommunityMembers(tt.members)
			}
			d, err := a.Decide(context.Background(), tt.viewer, graph.Snapshot{}, privatePost(author), tt.surface)
			if err != nil {
				t.Fatalf("Decide: %v", err)
			}
			if d.Verdict != tt.want {
				t.Errorf("verdict = %v, want %v", d.Verdict, tt.want)
			}
		})
	}

	t.Run("a public post never asks the seam", func(t *testing.T) {
		m := &fakeMembers{}
		a := newAudience(nil, noBlockOverflow)
		a.SetCommunityMembers(m)
		p := post("1", author)
		p.CommunityID, p.ConversationCommunityID = privateCID, privateCID // a PUBLIC community's post
		if d, err := a.Decide(context.Background(), outsider, graph.Snapshot{}, p, SurfaceList); err != nil || d.Verdict != Show {
			t.Fatalf("Decide = %v, %v, want Show", d.Verdict, err)
		}
		if m.calls != 0 {
			t.Errorf("IsMember calls = %d, want 0", m.calls)
		}
	})

	t.Run("a lookup error is UNAVAILABLE", func(t *testing.T) {
		a := newAudience(nil, noBlockOverflow)
		a.SetCommunityMembers(&fakeMembers{err: errors.New("boom")})
		_, err := a.Decide(context.Background(), member, graph.Snapshot{}, privatePost(author), SurfaceList)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeUnavailable {
			t.Fatalf("err = %v, want UNAVAILABLE", err)
		}
	})
}

// TestRefuseShare_PrivateCommunity: a private community's post is never reposted, quoted or shared, by anyone, its author
// and members included: FAILED_PRECONDITION + COMMUNITY_STATE reason=private_community. It needs no protected set.
func TestRefuseShare_PrivateCommunity(t *testing.T) {
	a := newAudience(nil, noBlockOverflow)
	for _, caller := range []string{"uid-author", "uid-member"} {
		err := a.RefuseShare(context.Background(), caller, privatePost("uid-author"))
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE ||
			ae.Metadata["reason"] != "private_community" {
			t.Errorf("RefuseShare(%s) = %v, want COMMUNITY_STATE private_community", caller, err)
		}
	}
	if err := a.RefuseShare(context.Background(), "uid-member", post("1", "uid-author")); err != nil {
		t.Errorf("RefuseShare(public post) = %v, want nil", err)
	}
}

// TestToView_CommunityMembersOnly: the wire flag follows PrivateCommunityID.
func TestToView_CommunityMembersOnly(t *testing.T) {
	if v := ToProto(privatePost("uid-author")); !v.GetCommunityMembersOnly() {
		t.Error("private post: community_members_only = false, want true")
	}
	if v := ToProto(post("1", "uid-author")); v.GetCommunityMembersOnly() {
		t.Error("public post: community_members_only = true, want false")
	}
}
