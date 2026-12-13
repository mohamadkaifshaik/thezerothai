package posts

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/cursor"
)

// newTopPagingEnv returns a service with a cursor key and a root post by testUID with n top-level replies by ext1.
func newTopPagingEnv(t *testing.T, n int) (*createEnv, *Post, []*Post) {
	t.Helper()
	e := newCreateEnv()
	now := time.Unix(1_700_000_000, 0)
	e.svc = New(Deps{
		Repo: e.repo, Cache: e.cache, Events: e.events, Directory: e.dir, Graph: e.graph,
		CursorKey: []byte("0123456789abcdef0123456789abcdef"), Now: func() time.Time { return now },
	}).(*service)
	e.dir.profiles["ext1"] = identity.Profile{UserID: "ext1", Handle: "ext1", DisplayName: "Ext 1", Status: identity.AccountStatusActive}
	ctx := context.Background()
	root, err := e.svc.Create(googleCtx(ctx, testUID), testUID, CreateInput{
		IdempotencyKey: "top-paging-root-00001", Text: "root", RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create root: %v", err)
	}
	replies := make([]*Post, 0, n)
	for i := 0; i < n; i++ {
		r, err := e.svc.Create(googleCtx(ctx, "ext1"), "ext1", CreateInput{
			IdempotencyKey: fmt.Sprintf("top-paging-reply-%05d", i), Text: fmt.Sprintf("reply number %d", i),
			ReplyToPostID: root.ID, RepliesEnabled: true,
		})
		if err != nil {
			t.Fatalf("create reply %d: %v", i, err)
		}
		replies = append(replies, r)
	}
	return e, root, replies
}

func topPage(t *testing.T, e *createEnv, root *Post, size int32, token string) *Thread {
	t.Helper()
	th, err := e.svc.GetThread(googleCtx(context.Background(), testUID), testUID, ThreadInput{
		PostID: root.ID, PageSize: size, PageToken: token, Sort: postsv1.ReplySort_REPLY_SORT_TOP,
	})
	if err != nil {
		t.Fatalf("GetThread top: %v", err)
	}
	return th
}

// A reply that gains likes after the first page is still shown, and one that loses likes is not shown twice.
func TestGetThread_TopSortNeitherSkipsNorRepeatsWhenLikesMove(t *testing.T) {
	e, root, replies := newTopPagingEnv(t, 6)
	for i, r := range replies {
		e.repo.docs[r.ID].LikeCount = int64(60 - 10*i) // 60, 50, 40, 30, 20, 10
	}

	page := topPage(t, e, root, 2, "")
	got := map[string]int{}
	var order []string
	for _, p := range page.Replies {
		got[p.ID]++
		order = append(order, p.ID)
	}
	if len(order) != 2 || order[0] != replies[0].ID || order[1] != replies[1].ID {
		t.Fatalf("page 1 = %v, want the two most liked", order)
	}

	// The least liked reply jumps above the cursor, and a reply already shown drops below it.
	e.repo.docs[replies[5].ID].LikeCount = 100
	e.repo.docs[replies[1].ID].LikeCount = 5

	for pages := 1; page.NextPageToken != ""; pages++ {
		if pages > 10 {
			t.Fatal("paging did not end")
		}
		page = topPage(t, e, root, 2, page.NextPageToken)
		for _, p := range page.Replies {
			got[p.ID]++
		}
	}
	for i, r := range replies {
		if got[r.ID] != 1 {
			t.Errorf("reply %d shown %d times, want once (all: %v)", i, got[r.ID], got)
		}
	}
}

// Past ThreadTopFrozenReplies the token goes back to the like-count keyset and paging still ends.
func TestGetThread_TopSortFallsBackToKeysetPastTheWindow(t *testing.T) {
	const n = 60
	e, root, replies := newTopPagingEnv(t, n)
	for i, r := range replies {
		e.repo.docs[r.ID].LikeCount = int64(n - i)
	}
	binding := threadSortBinding(testUID, root.ID, postsv1.ReplySort_REPLY_SORT_TOP)
	docIDOf := func(token string) string {
		t.Helper()
		cur, err := cursor.DecodeAt(e.svc.cursorKey, binding, token, e.svc.now())
		if err != nil {
			t.Fatalf("decode token: %v", err)
		}
		return cur.DocID
	}

	seen := map[string]bool{}
	p1 := topPage(t, e, root, ThreadMaxPageSize, "")
	if !strings.HasPrefix(docIDOf(p1.NextPageToken), topSeenPrefix) {
		t.Fatalf("page 1 token should carry the handed-out ids")
	}
	p2 := topPage(t, e, root, ThreadMaxPageSize, p1.NextPageToken)
	if p2.NextPageToken == "" {
		t.Fatal("page 2 read a full page and needs a next token")
	}
	if strings.HasPrefix(docIDOf(p2.NextPageToken), topSeenPrefix) {
		t.Fatalf("page 2 token should be a keyset token once %d replies were handed out", ThreadTopFrozenReplies)
	}
	p3 := topPage(t, e, root, ThreadMaxPageSize, p2.NextPageToken)
	for _, page := range []*Thread{p1, p2, p3} {
		for _, p := range page.Replies {
			if seen[p.ID] {
				t.Fatalf("reply %s shown twice", p.ID)
			}
			seen[p.ID] = true
		}
	}
	if len(seen) != n || p3.NextPageToken != "" {
		t.Fatalf("saw %d replies (want %d), last token %q", len(seen), n, p3.NextPageToken)
	}
}

func TestTopSeenTokenRoundTripAndRejects(t *testing.T) {
	in := []string{"1234567890123456789", "9876543210987654321", "1000000000000000000"}
	packed, err := encodeTopSeen(in)
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	out, ok := decodeTopSeen(packed)
	if !ok || strings.Join(out, ",") != strings.Join(in, ",") {
		t.Fatalf("round trip = %v, %v", out, ok)
	}
	if _, err := encodeTopSeen([]string{"12"}); err == nil {
		t.Fatal("a short id must not encode")
	}
	many := make([]string, ThreadTopFrozenReplies+1)
	for i := range many {
		many[i] = fmt.Sprintf("1%018d", i)
	}
	tooMany, err := encodeTopSeen(many)
	if err != nil {
		t.Fatalf("encode many: %v", err)
	}
	for name, raw := range map[string]string{
		"keyset token": "12:1234567890123456789",
		"empty":        topSeenPrefix,
		"not base64":   topSeenPrefix + "!!",
		"odd length":   topSeenPrefix + "AAAA",
		"too many":     tooMany,
	} {
		if _, ok := decodeTopSeen(raw); ok {
			t.Errorf("%s: decoded, want rejected", name)
		}
	}
}
