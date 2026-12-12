package timeline

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/communities"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

// joinedSet answers posts.CommunityMembers from "uid|cid" keys.
type joinedSet map[string]bool

func (j joinedSet) IsMember(_ context.Context, uid, cid string) (bool, error) {
	return j[uid+"|"+cid], nil
}

// TestCommunity_PrivateFeedIsForMembers: a PRIVATE community's feed answers its members (and the owner and moderators);
// anyone else gets FORBIDDEN private_community before any post read.
func TestCommunity_PrivateFeedIsForMembers(t *testing.T) {
	t.Parallel()
	c := newCommRig(t)
	// "PRIVATE" is communities.VisibilityPrivate, which timeline may not name.
	c.fc.set(func(cm *communities.Community) { cm.Visibility = "PRIVATE" })
	c.srv.Audience().SetCommunityMembers(joinedSet{"me|" + testCID: true})
	ps := c.seed(3, 100)
	for _, p := range ps {
		p.PrivateCommunityID = testCID
	}

	resp := c.must("", "", 20)
	if got := commIDs(resp); !slices.Equal(got, idsOf(ps)) {
		t.Fatalf("member page = %v, want all three", got)
	}
	if !resp.GetPosts()[0].GetPost().GetCommunityMembersOnly() {
		t.Error("community_members_only = false on a private community's post")
	}
	reads := len(c.cp.callsSnapshot())
	for _, caller := range []string{"stranger"} {
		_, err := c.get(caller, testCID, "", "", 20)
		var ae *apierr.Error
		if !errors.As(err, &ae) || ae.Code != connect.CodePermissionDenied || ae.Reason != commonv1.ErrorReason_ERROR_REASON_FORBIDDEN ||
			ae.Metadata["reason"] != "private_community" {
			t.Fatalf("%s: err = %v, want FORBIDDEN private_community", caller, err)
		}
	}
	if got := len(c.cp.callsSnapshot()); got != reads {
		t.Errorf("post queries = %d after a refusal, want %d", got, reads)
	}
	if _, err := c.get(testModUID, testCID, "", "", 20); err != nil {
		t.Errorf("moderator: %v", err)
	}
}

// TestHome_PrivateCommunityPostsAreNeverFannedOut: Home leaves a private community's posts out, even for a member who
// follows the author; the author's other posts stay.
func TestHome_PrivateCommunityPostsAreNeverFannedOut(t *testing.T) {
	r := newRig(t)
	authors := r.follow("me", 1)
	r.srv.Audience().SetCommunityMembers(joinedSet{"me|" + testCID: true})
	public := r.posts.add(authors[0], r.ms(-2*time.Second))
	private := r.posts.add(authors[0], r.ms(-time.Second))
	private.CommunityID, private.ConversationCommunityID, private.PrivateCommunityID = testCID, testCID, testCID
	resp, err := r.home("me", "", "", 20)
	if err != nil {
		t.Fatal(err)
	}
	if got := homeIDs(resp); !slices.Equal(got, []string{public.ID}) {
		t.Fatalf("home = %v, want only the public post %s", got, public.ID)
	}
}

// TestUser_PrivateCommunityPostsOnProfile: the author's profile lists a private community's post to its members and to the
// author, never to anyone else.
func TestUser_PrivateCommunityPostsOnProfile(t *testing.T) {
	r := newRig(t)
	r.follow("me", 1)
	author := "f1"
	r.srv.Audience().SetCommunityMembers(joinedSet{"me|" + testCID: true})
	public := r.posts.add(author, r.ms(-2*time.Second))
	private := r.posts.add(author, r.ms(-time.Second))
	private.CommunityID, private.ConversationCommunityID, private.PrivateCommunityID = testCID, testCID, testCID
	for caller, want := range map[string][]string{
		"me":     {private.ID, public.ID},
		author:   {private.ID, public.ID},
		"viewer": {public.ID},
	} {
		resp, err := r.user(caller, author, false, "", "", 20)
		if err != nil {
			t.Fatalf("%s: %v", caller, err)
		}
		if got := userIDs(resp); !slices.Equal(got, want) {
			t.Errorf("%s: profile = %v, want %v", caller, got, want)
		}
	}
}
