package posts

import (
	"context"
	"errors"
	"slices"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/graph"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func heldPost(author string, declined bool) *Post {
	p := post("1", author)
	p.ConversationCommunityID = privateCID
	if declined {
		p.CommunityDeclined = true
	} else {
		p.PendingCommunityID = privateCID
	}
	return p
}

// TestAudienceDecide_HeldByCommunity: a post waiting for (or declined by) post approval reaches its author only, members and
// moderators included nobody else, on every surface; the seam is never asked.
func TestAudienceDecide_HeldByCommunity(t *testing.T) {
	const author, member = "uid-author", "uid-member"
	for _, declined := range []bool{false, true} {
		m := &fakeMembers{joined: map[string]bool{member + "|" + privateCID: true}}
		a := newAudience(nil, noBlockOverflow)
		a.SetCommunityMembers(m)
		for _, tt := range []struct {
			viewer  string
			surface Surface
			want    Verdict
		}{
			{author, SurfaceDirect, Show},
			{author, SurfaceList, Show},
			{member, SurfaceDirect, NotFound},
			{member, SurfaceList, Drop},
			{member, SurfaceOwnList, Withheld},
			{"", SurfaceDirect, NotFound},
		} {
			d, err := a.Decide(context.Background(), tt.viewer, graph.Snapshot{}, heldPost(author, declined), tt.surface)
			if err != nil || d.Verdict != tt.want {
				t.Errorf("declined=%v viewer=%q surface=%v: verdict %v err %v, want %v", declined, tt.viewer, tt.surface, d.Verdict, err, tt.want)
			}
		}
		if m.calls != 0 {
			t.Errorf("declined=%v: IsMember calls = %d, want 0", declined, m.calls)
		}
	}
}

// TestRefuseShare_HeldByCommunity: a held post is never reposted, quoted or shared, its author included: COMMUNITY_STATE post_pending.
func TestRefuseShare_HeldByCommunity(t *testing.T) {
	a := newAudience(nil, noBlockOverflow)
	for _, declined := range []bool{false, true} {
		err := a.RefuseShare(context.Background(), "uid-author", heldPost("uid-author", declined))
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodeFailedPrecondition || ae.Reason != commonv1.ErrorReason_ERROR_REASON_COMMUNITY_STATE ||
			ae.Metadata["reason"] != "post_pending" {
			t.Errorf("declined=%v: RefuseShare = %v, want COMMUNITY_STATE post_pending", declined, err)
		}
	}
}

// TestToProto_CommunityPostState: the wire state follows the stored fields.
func TestToProto_CommunityPostState(t *testing.T) {
	for _, tt := range []struct {
		p    *Post
		want postsv1.CommunityPostState
	}{
		{post("1", "a"), postsv1.CommunityPostState_COMMUNITY_POST_STATE_UNSPECIFIED},
		{heldPost("a", false), postsv1.CommunityPostState_COMMUNITY_POST_STATE_PENDING},
		{heldPost("a", true), postsv1.CommunityPostState_COMMUNITY_POST_STATE_DECLINED},
	} {
		if got := ToProto(tt.p).GetCommunityPostState(); got != tt.want {
			t.Errorf("state = %v, want %v", got, tt.want)
		}
	}
}

// TestHoldForApproval: the feed key moves to the queue key; the label and the conversation community stay.
func TestHoldForApproval(t *testing.T) {
	p := &Post{CommunityID: testCommunityID, ConversationCommunityID: testCommunityID, Community: &CommunityLabel{ID: testCommunityID}}
	holdForApproval(p)
	if p.CommunityID != "" || p.PendingCommunityID != testCommunityID || p.ConversationCommunityID != testCommunityID || p.Community == nil {
		t.Fatalf("held = %+v", p)
	}
}

// TestDoc_HeldRoundTrip: pendingCommunityId and communityDeclined are stored, read back and projected for trends.
func TestDoc_HeldRoundTrip(t *testing.T) {
	for _, declined := range []bool{false, true} {
		p := heldPost("a", declined)
		got := toDoc(p).toPost(p.ID)
		if got.PendingCommunityID != p.PendingCommunityID || got.CommunityDeclined != declined || !got.HeldByCommunity() {
			t.Fatalf("round trip = pending %q declined %v", got.PendingCommunityID, got.CommunityDeclined)
		}
	}
	for _, f := range []string{"pendingCommunityId", "communityDeclined"} {
		if !slices.Contains(createdAfterFields, f) {
			t.Fatalf("the CreatedAfter / Recent projection must carry %s (trends leave held posts out)", f)
		}
	}
}

// TestDecideUpdates: approve sets the feed key and clears the queue key; decline clears it and marks the post declined.
func TestDecideUpdates(t *testing.T) {
	if u := decideUpdates(testCommunityID, true); len(u) != 2 || u[0].Path != "communityId" || u[0].Value != testCommunityID || u[1].Path != "pendingCommunityId" {
		t.Fatalf("approve = %+v", u)
	}
	if u := decideUpdates(testCommunityID, false); len(u) != 2 || u[0].Path != "pendingCommunityId" || u[1].Path != "communityDeclined" || u[1].Value != true {
		t.Fatalf("decline = %+v", u)
	}
}
