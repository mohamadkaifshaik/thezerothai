package posts

import (
	"context"
	"errors"
	"strings"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

// ArticleEdit is the article side of an update to a published article (articles.UpdateArticle). EditArticle calls
// LoadForEdit inside the post's transaction, before any write; the claim it returns carries the refreshed preview and
// writes the article's own changes (and any new inline image claims) into the same batch as the post's preview.
type ArticleEdit interface {
	LoadForEdit(ctx context.Context, tx *firestore.Transaction) (ArticleEditClaim, error)
}

// ArticleEditClaim is a loaded ArticleEdit: Preview is the new title, excerpt and read time (the article id and cover
// are kept from the post), Links are the links of the new body, Apply writes the article side of the edit.
type ArticleEditClaim interface {
	Preview() ArticlePreview
	Links() []string
	Apply(b store.Batch, postID string)
}

// ArticleEditor refreshes the preview of a published article's post. The posts service built by New implements it;
// EditorOf finds it.
type ArticleEditor interface {
	EditArticle(ctx context.Context, uid, postID, articleID string, edit ArticleEdit) (*Post, error)
}

// EditorOf returns the ArticleEditor of a posts Service built by New, or nil for any other implementation.
func EditorOf(svc Service) ArticleEditor {
	if e, ok := svc.(ArticleEditor); ok {
		return e
	}
	return nil
}

var _ ArticleEditor = (*service)(nil)

// EditArticle rewrites the article preview of uid's post postID, which must be the live root post of article articleID,
// in one transaction with the article's own change. The post's text, hashtags, links and media stay as published. A
// post whose text was the old title (a publish without a caption) is marked textIsTitle, so cards keep hiding it.
func (s *service) EditArticle(ctx context.Context, uid, postID, articleID string, edit ArticleEdit) (*Post, error) {
	r, ok := s.repo.(*FirestoreRepo)
	if !ok {
		return nil, connect.NewError(connect.CodeUnimplemented, errors.New("article edits need the Firestore repo"))
	}
	p, err := r.EditArticle(ctx, uid, postID, articleID, edit)
	if err != nil {
		return nil, err
	}
	if s.cache != nil {
		// Drop the cached post rather than store p: counters move on their own path, and the next read fills it.
		s.cache.DeletePost(postID)
	}
	return p, nil
}

// EditArticle is the storage side of service.EditArticle (the caller drops the post from its cache).
func (r *FirestoreRepo) EditArticle(ctx context.Context, uid, postID, articleID string, edit ArticleEdit) (*Post, error) {
	notFound := connect.NewError(connect.CodeNotFound, errors.New("post not found"))
	var out *Post
	err := r.client.RunTransaction(ctx, func(ctx context.Context, tx *firestore.Transaction) error {
		ref := r.client.Collection(postsCollection).Doc(postID)
		snap, err := tx.Get(ref)
		if status.Code(err) == codes.NotFound {
			return notFound
		}
		if err != nil {
			return err
		}
		var d postDoc
		if err = snap.DataTo(&d); err != nil {
			return err
		}
		if d.AuthorID != uid || d.IsReply || d.Article == nil || d.Article.ArticleID != articleID || d.Moderation != "" {
			return notFound
		}
		claim, err := edit.LoadForEdit(ctx, tx)
		if err != nil {
			return err
		}
		next := *d.Article
		pv := claim.Preview()
		next.Title, next.Excerpt, next.ReadMinutes = pv.Title, pv.Excerpt, pv.ReadMinutes
		next.TextIsTitle = d.Article.TextIsTitle || (d.Text == d.Article.Title && next.Title != d.Article.Title)
		b := store.NewFirestoreTxBatch(tx)
		// The keys a site flagged later is matched on: of the post's text and of the body as it reads now.
		keys := PostLinkKeys(strings.Join(append([]string{d.Text}, claim.Links()...), "\n"))
		b.Update(ref, []firestore.Update{{Path: "article", Value: &next}, {Path: "linkKeys", Value: keys}})
		claim.Apply(b, postID)
		if err = b.Err(); err != nil {
			return err
		}
		d.Article, d.LinkKeys = &next, keys
		out = d.toPost(postID)
		return nil
	})
	return out, err
}
