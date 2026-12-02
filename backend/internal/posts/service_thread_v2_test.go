package posts

import (
	"context"
	"testing"
	"time"

	"connectrpc.com/connect"

	postsv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/identity"
)

func TestAuthorThread_InterleavedExternalRepliesAndSortTop(t *testing.T) {
	e := newCreateEnv()
	now := time.Unix(1_700_000_000, 0)
	e.svc = New(Deps{
		Repo: e.repo, Cache: e.cache, Events: e.events, Directory: e.dir, Graph: e.graph,
		CursorKey: []byte("0123456789abcdef0123456789abcdef"), Now: func() time.Time { return now },
	}).(*service)
	e.dir.profiles["ext1"] = identity.Profile{UserID: "ext1", Handle: "ext1", DisplayName: "Ext 1", Status: identity.AccountStatusActive}
	e.dir.profiles["ext2"] = identity.Profile{UserID: "ext2", Handle: "ext2", DisplayName: "Ext 2", Status: identity.AccountStatusActive}
	ctx := context.Background()

	// 1/3 root post by testUID.
	p1, err := e.svc.Create(googleCtx(ctx, testUID), testUID, CreateInput{
		IdempotencyKey: "thread-v2-key-p1-0001", Text: "part 1/3", RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create p1: %v", err)
	}
	if p1.IsAuthorThread || p1.ThreadIndex != 0 || p1.RootAuthorID != testUID || p1.TopReplyID != "" {
		t.Fatalf("unexpected p1 thread fields: %+v", p1)
	}

	// External reply arrives BEFORE author posts 2/3.
	extA, err := e.svc.Create(googleCtx(ctx, "ext1"), "ext1", CreateInput{
		IdempotencyKey: "thread-v2-key-extA-0002", Text: "early external reply", ReplyToPostID: p1.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create extA: %v", err)
	}
	if extA.IsAuthorThread || extA.TopReplyID != "" || extA.RootAuthorID != testUID {
		t.Fatalf("unexpected extA fields: %+v", extA)
	}

	// Author posts 2/3 and 3/3.
	p2, err := e.svc.Create(googleCtx(ctx, testUID), testUID, CreateInput{
		IdempotencyKey: "thread-v2-key-p2-0003", Text: "part 2/3", ReplyToPostID: p1.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create p2: %v", err)
	}
	if !p2.IsAuthorThread || p2.ThreadIndex != 1 || p2.TopReplyID != "" {
		t.Fatalf("unexpected p2 fields: %+v", p2)
	}
	p3, err := e.svc.Create(googleCtx(ctx, testUID), testUID, CreateInput{
		IdempotencyKey: "thread-v2-key-p3-0004", Text: "part 3/3", ReplyToPostID: p2.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create p3: %v", err)
	}
	if !p3.IsAuthorThread || p3.ThreadIndex != 2 || p3.TopReplyID != "" {
		t.Fatalf("unexpected p3 fields: %+v", p3)
	}
	// Root was promoted in the transaction.
	if root := e.repo.docs[p1.ID]; !root.IsAuthorThread || root.ThreadLength != 3 {
		t.Fatalf("root not promoted: isAuthorThread=%v threadLength=%d", root.IsAuthorThread, root.ThreadLength)
	}

	// External reply to 2/3 is still a top-level external reply (topReplyId == "").
	extB, err := e.svc.Create(googleCtx(ctx, "ext2"), "ext2", CreateInput{
		IdempotencyKey: "thread-v2-key-extB-0005", Text: "reply on part 2", ReplyToPostID: p2.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create extB: %v", err)
	}
	if extB.IsAuthorThread || extB.TopReplyID != "" {
		t.Fatalf("extB should be top-level external reply: %+v", extB)
	}
	e.repo.docs[extA.ID].LikeCount = 2
	e.repo.docs[extB.ID].LikeCount = 10

	// Nested reply under extA by the ROOT AUTHOR must NOT be marked isAuthorThread; it inherits topReplyId = extA.ID.
	nested1, err := e.svc.Create(googleCtx(ctx, testUID), testUID, CreateInput{
		IdempotencyKey: "thread-v2-key-n1-0006", Text: "author replying to extA", ReplyToPostID: extA.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create nested1: %v", err)
	}
	if nested1.IsAuthorThread || nested1.TopReplyID != extA.ID {
		t.Fatalf("nested1 should have isAuthorThread=false topReplyId=%s, got %+v", extA.ID, nested1)
	}
	// Depth-3 reply under nested1 also inherits topReplyId = extA.ID.
	nested2, err := e.svc.Create(googleCtx(ctx, "ext1"), "ext1", CreateInput{
		IdempotencyKey: "thread-v2-key-n2-0007", Text: "depth 3", ReplyToPostID: nested1.ID, RepliesEnabled: true,
	})
	if err != nil {
		t.Fatalf("create nested2: %v", err)
	}
	if nested2.TopReplyID != extA.ID {
		t.Fatalf("nested2 should inherit topReplyId=%s, got %q", extA.ID, nested2.TopReplyID)
	}

	// GetThread with REPLY_SORT_TOP (page size 1) returns complete 1/3..3/3 in AuthorThread on page 1,
	// extB (10 likes) first in Replies, and excludes nested1/nested2 from Replies.
	th1, err := e.svc.GetThread(googleCtx(ctx, testUID), testUID, ThreadInput{
		PostID: p1.ID, PageSize: 1, Sort: postsv1.ReplySort_REPLY_SORT_TOP,
	})
	if err != nil {
		t.Fatalf("GetThread page 1: %v", err)
	}
	if len(th1.AuthorThread) != 3 || th1.AuthorThread[0].ID != p1.ID || th1.AuthorThread[1].ID != p2.ID || th1.AuthorThread[2].ID != p3.ID {
		t.Fatalf("unexpected author_thread: %+v", th1.AuthorThread)
	}
	if len(th1.Replies) != 1 || th1.Replies[0].ID != extB.ID {
		t.Fatalf("expected extB first by likes, got %+v", th1.Replies)
	}
	if th1.NextPageToken == "" {
		t.Fatal("expected next_page_token on page 1")
	}

	// Page 2 skips AuthorThread and returns extA (2 likes).
	th2, err := e.svc.GetThread(googleCtx(ctx, testUID), testUID, ThreadInput{
		PostID: p1.ID, PageSize: 1, PageToken: th1.NextPageToken, Sort: postsv1.ReplySort_REPLY_SORT_TOP,
	})
	if err != nil {
		t.Fatalf("GetThread page 2: %v", err)
	}
	if len(th2.AuthorThread) != 0 {
		t.Fatalf("expected empty author_thread on page 2, got %d", len(th2.AuthorThread))
	}
	if len(th2.Replies) != 1 || th2.Replies[0].ID != extA.ID {
		t.Fatalf("expected extA on page 2, got %+v", th2.Replies)
	}

	// ListSubReplies returns nested1 and nested2 in chronological order under extA.
	sub1, err := e.svc.ListSubReplies(googleCtx(ctx, testUID), testUID, SubRepliesInput{
		ConversationID: p1.ID, TopReplyID: extA.ID, PageSize: 1,
	})
	if err != nil {
		t.Fatalf("ListSubReplies page 1: %v", err)
	}
	if len(sub1.Replies) != 1 || sub1.Replies[0].ID != nested1.ID || sub1.NextPageToken == "" {
		t.Fatalf("unexpected sub1: %+v", sub1)
	}
	sub2, err := e.svc.ListSubReplies(googleCtx(ctx, testUID), testUID, SubRepliesInput{
		ConversationID: p1.ID, TopReplyID: extA.ID, PageSize: 5, PageToken: sub1.NextPageToken,
	})
	if err != nil {
		t.Fatalf("ListSubReplies page 2: %v", err)
	}
	if len(sub2.Replies) != 1 || sub2.Replies[0].ID != nested2.ID || sub2.NextPageToken != "" {
		t.Fatalf("unexpected sub2: %+v", sub2)
	}

	// Server.ListSubReplies RPC handler works end-to-end.
	srv := NewServer(e.svc, &fakeFlags{on: true})
	resp, err := srv.ListSubReplies(googleCtx(ctx, testUID), connect.NewRequest(&postsv1.ListSubRepliesRequest{
		ConversationId: p1.ID, TopReplyId: extA.ID, PageSize: 10,
	}))
	if err != nil {
		t.Fatalf("Server.ListSubReplies: %v", err)
	}
	if len(resp.Msg.Replies) != 2 || resp.Msg.Replies[0].Post.PostId != nested1.ID || resp.Msg.Replies[1].Post.PostId != nested2.ID {
		t.Fatalf("unexpected Server.ListSubReplies response: %+v", resp.Msg.Replies)
	}
}
