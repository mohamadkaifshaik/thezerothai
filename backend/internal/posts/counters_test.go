package posts

import (
	"errors"
	"testing"

	"connectrpc.com/connect"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
)

func TestServer_GetPostCounters(t *testing.T) {
	SetViewCountRule(ViewCountRule{Threshold: 100})
	t.Cleanup(func() { viewRule.Store(nil) })
	e := newDeleteEnv()
	p1 := post("1000000000000000001", testUID)
	p1.LikeCount, p1.RepostCount, p1.ReplyCount, p1.QuoteCount, p1.ShareCount, p1.ViewCount = 12, 3, 4, 1, 2, 500
	p2 := post("1000000000000000002", otherUID)
	p2.LikeCount, p2.ReplyCount, p2.ViewCount = 7, 1, 99
	p3 := post("1000000000000000003", otherUID)
	p3.ViewCount = 100
	e.repo.docs[p3.ID] = p3
	e.repo.docs[p1.ID] = p1
	e.repo.docs[p2.ID] = p2

	srv := NewServer(e.svc, &fakeFlags{on: true})
	ctx := callerCtx(testUID)

	// Valid batch with duplicate and missing id: returns visible posts in order.
	resp, err := srv.GetPostCounters(ctx, connect.NewRequest(&postsv1.GetPostCountersRequest{
		PostIds: []string{p1.ID, "1000000000000000404", p1.ID, p2.ID, p3.ID},
	}))
	if err != nil {
		t.Fatalf("GetPostCounters: %v", err)
	}
	if len(resp.Msg.Counters) != 3 {
		t.Fatalf("len = %d, want 3", len(resp.Msg.Counters))
	}
	c1 := resp.Msg.Counters[0]
	if c1.PostId != p1.ID || c1.LikeCount != 12 || c1.RepostCount != 3 || c1.ReplyCount != 4 || c1.QuoteCount != 1 || c1.ShareCount != 2 || c1.ViewCount != 500 {
		t.Fatalf("c1 = %+v", c1)
	}
	if resp.Msg.Counters[1].PostId != p2.ID || resp.Msg.Counters[1].LikeCount != 7 {
		t.Fatalf("c2 = %+v", resp.Msg.Counters[1])
	}

	// Another account's views follow the rule of PostView.view_count: hidden below the threshold.
	if got := resp.Msg.Counters[1].ViewCount; got != 0 {
		t.Errorf("views below the threshold = %d, want 0", got)
	}
	if got := resp.Msg.Counters[2].ViewCount; got != 100 {
		t.Errorf("views at the threshold = %d, want 100", got)
	}

	// Rejects malformed id.
	var ae *apierr.Error
	if _, err := srv.GetPostCounters(ctx, connect.NewRequest(&postsv1.GetPostCountersRequest{
		PostIds: []string{"bad-id"},
	})); !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
		t.Fatalf("malformed id err = %v, want InvalidArgument", err)
	}

	// Rejects >30 ids.
	tooMany := make([]string, maxPostCountersBatch+1)
	for i := range tooMany {
		tooMany[i] = p1.ID
	}
	if _, err := srv.GetPostCounters(ctx, connect.NewRequest(&postsv1.GetPostCountersRequest{
		PostIds: tooMany,
	})); !errors.As(err, &ae) || ae.Code != connect.CodeInvalidArgument {
		t.Fatalf(">30 ids err = %v, want InvalidArgument", err)
	}
}
