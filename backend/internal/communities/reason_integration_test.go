//go:build integration

package communities

import (
	"context"
	"testing"

	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

// A reason is stored with the hide and the ban it was given for, shows in the log and the hidden queue, and leaves with the account it
// was written by or about; the reasons of other people's entries stay.
func TestReason_StoredShownAndErased(t *testing.T) {
	e := newModEnv(t)
	e.repo.WithHiddenPosts(posts.NewCommunityModerator(e.client))
	e.setPostField(t, modPostA, "conversationCommunityId", modCID)
	ctx := context.Background()
	if err := e.svc.HideCommunityPost(ctx, "mod1", PostActionInput{Key: key(1), CommunityID: modCID, PostID: modPostA, Reason: "Off topic"}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.SetMemberRole(ctx, "owner", RoleInput{Key: key(2), CommunityID: modCID, UserID: "target", Action: RoleActionBan, Reason: "Spam"}); err != nil {
		t.Fatal(err)
	}
	reasons := func() []string {
		var out []string
		for _, l := range e.community(t, modCID).Modlog {
			out = append(out, l.Reason)
		}
		return out
	}
	if got := reasons(); len(got) != 2 || got[0] != "Off topic" || got[1] != "Spam" {
		t.Fatalf("stored reasons = %q", got)
	}
	page, err := e.hiddenPage("owner", 0, "")
	if err != nil || len(page.Items) != 1 || page.Items[0].Reason != "Off topic" || page.Items[0].HiddenBy == nil || page.Items[0].HiddenBy.UserID != "mod1" {
		t.Errorf("hidden queue = %+v, %v", page.Items, err)
	}
	e.purgeAll(t, "target", 10)
	if got := reasons(); got[0] != "Off topic" || got[1] != "" {
		t.Errorf("after the banned account left = %q, want only its reason gone", got)
	}
}
