//go:build integration

package communities

import (
	"context"
	"testing"

	"connectrpc.com/connect"

	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
)

func (e *env) hiddenPage(uid string, size int32, token string) (HiddenPostsPage, error) {
	return e.svc.ListHiddenCommunityPosts(context.Background(), uid, HiddenInput{CommunityID: modCID, PageSize: size, PageToken: token})
}

func hiddenIDs(p HiddenPostsPage) []string {
	out := make([]string, len(p.Items))
	for i, r := range p.Items {
		out[i] = r.PostID
	}
	return out
}

// The Hidden posts queue lists what a moderator hid and may restore, in post id order and in sealed pages; a restore takes the post
// off the queue; a platform takedown is never listed; members and outsiders are refused before the posts are read.
func TestListHiddenCommunityPosts_QueueOnTheEmulator(t *testing.T) {
	e := newModEnv(t)
	e.repo.WithHiddenPosts(posts.NewCommunityModerator(e.client))
	e.svc.d.CursorKey = []byte("0123456789abcdef0123456789abcdef")
	ctx := context.Background()
	for _, p := range []string{modPostA, modPostB, modPostC} {
		e.setPostField(t, p, "conversationCommunityId", modCID)
	}
	for i, p := range []string{modPostA, modPostB, modPostC} {
		if err := e.hide(ctx, "mod1", 1+i, p); err != nil {
			t.Fatal(err)
		}
	}
	// the platform takes modPostC down: it stays hidden but leaves the moderator's queue
	e.setPostField(t, modPostC, "moderation", "TAKEN_DOWN")

	first, err := e.hiddenPage("mod2", 2, "")
	if err != nil {
		t.Fatal(err)
	}
	if got := hiddenIDs(first); len(got) != 2 || got[0] != modPostA || got[1] != modPostB || first.NextPageToken == "" {
		t.Fatalf("first page = %v next=%q, want [A B] and a token", got, first.NextPageToken)
	}
	if first.Items[0].Reply || first.Items[0].HiddenAt.IsZero() {
		t.Errorf("row = %+v, want a root with its hide time", first.Items[0])
	}
	second, err := e.hiddenPage("mod2", 2, first.NextPageToken)
	if err != nil {
		t.Fatal(err)
	}
	if len(second.Items) != 0 || second.NextPageToken != "" {
		t.Errorf("second page = %+v, want empty (the takedown is skipped) and no token", second)
	}
	// the token is bound to the caller
	_, err = e.hiddenPage("owner", 2, first.NextPageToken)
	wantAPIErr(t, err, connect.CodeInvalidArgument, commonv1.ErrorReason_ERROR_REASON_VALIDATION, map[string]string{"field": "page_token"})

	// a restore takes the post off the queue
	if err := e.restore(ctx, "owner", 10, modPostA); err != nil {
		t.Fatal(err)
	}
	all, err := e.hiddenPage("owner", 0, "")
	if err != nil {
		t.Fatal(err)
	}
	if got := hiddenIDs(all); len(got) != 1 || got[0] != modPostB || all.NextPageToken != "" {
		t.Errorf("after the restore = %v next=%q, want [B]", got, all.NextPageToken)
	}

	for _, uid := range []string{"member", "banned", "stranger"} {
		_, err := e.hiddenPage(uid, 0, "")
		wantReason(t, err, connect.CodePermissionDenied, commonv1.ErrorReason_ERROR_REASON_FORBIDDEN, "not_moderator")
	}
}
