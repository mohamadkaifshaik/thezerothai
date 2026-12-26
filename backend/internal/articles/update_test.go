package articles

import (
	"context"
	"testing"

	"connectrpc.com/connect"
	av "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
)

// fakeEditor stands in for posts.EditArticle: it applies the intent's change to the memory repo (the Firestore
// transaction is covered by TestFirestoreArticleUpdateRefreshesPreview).
type fakeEditor struct {
	repo  *memoryRepo
	calls int
	post  *posts.Post
}

func (f *fakeEditor) EditArticle(ctx context.Context, uid, postID, articleID string, edit posts.ArticleEdit) (*posts.Post, error) {
	f.calls++
	e := edit.(*editIntent)
	cur, err := f.repo.get(ctx, articleID)
	if err != nil {
		return nil, err
	}
	if cur.Revision != e.expected.Revision {
		return nil, conflict()
	}
	next := *cur
	next.Title, next.Body, next.Revision = e.title, e.body, cur.Revision+1
	at := e.now
	next.EditedAt = &at
	if _, err = f.repo.change(ctx, articleID, func(*record) (*record, error) { return &next, nil }); err != nil {
		return nil, err
	}
	e.result = &next
	f.post.Article.Title = e.title
	return f.post, nil
}

func update(rev int64, title string) *connect.Request[av.UpdateArticleRequest] {
	return connect.NewRequest(&av.UpdateArticleRequest{ArticleId: testID, ExpectedRevision: rev, Title: title, BodyJson: testBody})
}

func TestUpdatePublishedArticle(t *testing.T) {
	s, r, p, ctx := setup()
	ed := &fakeEditor{repo: r}
	s.editor = ed
	save(t, s, ctx)
	// A draft is not updated: it is saved.
	if _, err := s.UpdateArticle(ctx, update(1, "New")); apierr.ToConnect(err).Code() != connect.CodeFailedPrecondition {
		t.Fatalf("update of a draft: %v", err)
	}
	pub, err := s.PublishArticle(ctx, publication())
	if err != nil {
		t.Fatal(err)
	}
	ed.post = p.created[firstKey(p)]
	rev := pub.Msg.Article.Revision
	// Content must pass the publish rules.
	if _, err = s.UpdateArticle(ctx, update(rev, " ")); apierr.ToConnect(err).Code() != connect.CodeInvalidArgument {
		t.Fatalf("blank title: %v", err)
	}
	if _, err = s.UpdateArticle(ctx, update(rev-1, "New")); connect.CodeOf(err) != connect.CodeAborted {
		t.Fatalf("stale revision: %v", err)
	}
	bob := authn.WithClaims(ctx, authn.Claims{UID: "bob"})
	if _, err = s.UpdateArticle(bob, update(rev, "New")); connect.CodeOf(err) != connect.CodeNotFound {
		t.Fatalf("foreign update: %v", err)
	}
	if ed.calls != 0 {
		t.Fatalf("refused updates reached the editor %d times", ed.calls)
	}
	res, err := s.UpdateArticle(ctx, update(rev, "New"))
	if err != nil {
		t.Fatal(err)
	}
	a := res.Msg.Article
	if a.Title != "New" || a.Revision != rev+1 || a.EditedAt == nil || a.PostId == "" || res.Msg.Post == nil {
		t.Fatalf("updated article = %v", a)
	}
	// A retry of the update that landed answers the stored article without a second edit.
	again, err := s.UpdateArticle(ctx, update(rev, "New"))
	if err != nil || again.Msg.Article.Revision != rev+1 || ed.calls != 1 {
		t.Fatalf("replay: %v, calls %d", err, ed.calls)
	}
	// The same revision with different content is a conflict.
	if _, err = s.UpdateArticle(ctx, update(rev, "Other")); connect.CodeOf(err) != connect.CodeAborted {
		t.Fatalf("stale different update: %v", err)
	}
}

func firstKey(p *fakePosts) string {
	for k := range p.created {
		return k
	}
	return ""
}
