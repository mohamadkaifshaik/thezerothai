package articles

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	av "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	commonv1 "github.com/dzeroth/dzeroth/backend/gen/dzeroth/common/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/store"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
)

func notPublished() error {
	return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED,
		"article is not published; save and publish it").WithMeta("reason", "not_published")
}

// UpdateArticle replaces the title and body of the caller's published article and refreshes its post's preview, in one
// transaction (posts.ArticleEditor). The cover, caption, reply policy and the post's text stay as published.
func (s *Server) UpdateArticle(ctx context.Context, req *connect.Request[av.UpdateArticleRequest]) (*connect.Response[av.UpdateArticleResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	id := m.GetArticleId()
	if err = validArticleID(id); err != nil {
		return nil, err
	}
	info, err := inspectContent(m.GetTitle(), m.GetBodyJson(), true)
	if err != nil {
		return nil, err
	}
	current, err := s.repo.get(ctx, id)
	if err != nil {
		return nil, err
	}
	if err = own(current, uid); err != nil {
		return nil, err
	}
	if !current.Published {
		return nil, notPublished()
	}
	// A retry of an update that already landed answers the stored article instead of a conflict.
	replay := current.Revision == m.GetExpectedRevision()+1 && current.EditedAt != nil && current.Title == m.GetTitle() && current.Body == m.GetBodyJson()
	if !replay {
		if current.Revision != m.GetExpectedRevision() {
			return nil, conflict()
		}
		if err = s.checkScamLinks(ctx, info.Links); err != nil {
			return nil, err
		}
		if current.CoverMediaID != "" && slices.Contains(info.ImageIDs, current.CoverMediaID) {
			return nil, apierr.Validation("cover_media_id", "a cover image cannot also be an inline image")
		}
		onPost, err := s.checkUpdateImages(ctx, uid, current, info.ImageIDs)
		if err != nil {
			return nil, err
		}
		if s.editor == nil {
			return nil, connect.NewError(connect.CodeUnavailable, errors.New("article updates are unavailable"))
		}
		edit := &editIntent{repo: s.repo, expected: current, title: m.GetTitle(), body: m.GetBodyJson(), info: info, now: s.now().UTC(), uid: uid, images: s.attacher, onPost: onPost}
		if _, err = s.editor.EditArticle(ctx, uid, current.PostID, id, edit); err != nil {
			return nil, err
		}
		current = edit.result
	}
	p, err := s.audience.GetForViewer(ctx, uid, current.PostID)
	if err != nil {
		return nil, audienceErr(err)
	}
	article := wire(current)
	cover(article, p)
	s.withImages(ctx, article, current, current.PostID)
	return connect.NewResponse(&av.UpdateArticleResponse{Article: article, Post: s.postWire(ctx, p, uid)}), nil
}

// checkUpdateImages applies the image rules to the inline images an update adds to a published article: one already
// attached to the article's post (dropped by an earlier update and put back) is kept as it is and returned; any other must
// pass the save rules (flag, the author's, usable, unattached). The claim inside the transaction is the authoritative
// check; this answers early with the same errors as a draft save.
func (s *Server) checkUpdateImages(ctx context.Context, uid string, current *record, imageIDs []string) (map[string]bool, error) {
	var added []string
	for _, id := range imageIDs {
		if !slices.Contains(current.ImageMediaIDs, id) {
			added = append(added, id)
		}
	}
	if len(added) == 0 {
		return nil, nil
	}
	if s.images == nil {
		return nil, connect.NewError(connect.CodeUnavailable, errors.New("article image verification unavailable"))
	}
	attached, err := s.images.ResolveArticleImages(ctx, uid, current.PostID, added)
	if err != nil {
		return nil, fmt.Errorf("articles: verify images: %w", err)
	}
	onPost := map[string]bool{}
	var fresh []string
	for _, id := range added {
		if attached[id] != nil {
			onPost[id] = true
		} else {
			fresh = append(fresh, id)
		}
	}
	if len(fresh) == 0 {
		return onPost, nil
	}
	if !s.imagesEnabled(uid) {
		return nil, apierr.Validation("body", "inline images are not available for this account yet")
	}
	usable, err := s.images.ResolveArticleImages(ctx, uid, "", fresh)
	if err != nil {
		return nil, fmt.Errorf("articles: verify images: %w", err)
	}
	if len(usable) != len(fresh) {
		return nil, ErrImageNotReady
	}
	return onPost, nil
}

// editIntent is the article side of UpdateArticle, run by posts.EditArticle inside the post's transaction.
type editIntent struct {
	repo     repository
	expected *record
	title    string
	body     string
	info     contentInfo
	now      time.Time
	uid      string
	images   ImageAttacher
	// onPost are images the published article does not name but that are attached to its post already (dropped by an
	// earlier update, then put back): they need no claim.
	onPost map[string]bool
	// result is the article as written, set by LoadForEdit (the last attempt of the transaction wins).
	result *record
}

type editClaim struct {
	ref     *firestore.DocumentRef
	next    record
	preview posts.ArticlePreview
	images  ImageClaim
	links   []string // the links of the edited body
}

func (e *editIntent) LoadForEdit(ctx context.Context, tx *firestore.Transaction) (posts.ArticleEditClaim, error) {
	r := e.repo.(*firestoreRepo)
	ref := r.client.Collection("articles").Doc(e.expected.ID)
	d, err := tx.Get(ref)
	if status.Code(err) == codes.NotFound {
		return nil, missing()
	}
	if err != nil {
		return nil, err
	}
	var a record
	if err = d.DataTo(&a); err != nil {
		return nil, err
	}
	a.ID = e.expected.ID
	if a.AuthorID != e.uid {
		return nil, missing()
	}
	if !a.Published || a.PostID != e.expected.PostID {
		return nil, notPublished()
	}
	if a.Revision != e.expected.Revision {
		return nil, conflict()
	}
	// Only images the published article does not hold yet are claimed for the post; the ones it keeps are attached
	// already. An image the update drops stays attached to the post and goes with it.
	var added []string
	for _, id := range e.info.ImageIDs {
		if !slices.Contains(a.ImageMediaIDs, id) && !e.onPost[id] {
			added = append(added, id)
		}
	}
	var claim ImageClaim
	if len(added) > 0 {
		if e.images == nil {
			return nil, connect.NewError(connect.CodeUnavailable, errors.New("article image verification unavailable"))
		}
		if claim, err = e.images.LoadForArticle(ctx, tx, e.uid, added); err != nil {
			return nil, err
		}
	}
	next := a
	next.Title = e.title
	next.Body = e.body
	next.Excerpt = e.info.Excerpt
	next.ImageMediaIDs = e.info.ImageIDs
	next.Revision++
	at := e.now
	next.EditedAt = &at
	e.result = &next
	return &editClaim{ref: ref, next: next, images: claim, links: e.info.Links, preview: posts.ArticlePreview{ArticleID: a.ID, Title: e.title, Excerpt: e.info.Excerpt, ReadMinutes: readMinutes(e.info.Words)}}, nil
}

func (c *editClaim) Preview() posts.ArticlePreview { return c.preview }
func (c *editClaim) Links() []string               { return c.links }
func (c *editClaim) Apply(b store.Batch, postID string) {
	b.Set(c.ref, &c.next)
	if c.images != nil {
		c.images.Attach(b, postID)
	}
}

// reasonScamLink is UpdateArticle's FAILED_PRECONDITION reason for a body link on the scam-link list.
const reasonScamLink = "scam_link"

// checkScamLinks refuses an update of a published article whose body links to a page on the Full Story scam-link list
// (Full Story audit P1-4): published posts cannot be edited, so an article is the one place a scam link could be added
// after publication. It runs only while Full Story is not globally off, and a failed lookup lets the edit through
// (logged without the links), as the post-creation check does.
func (s *Server) checkScamLinks(ctx context.Context, links []string) error {
	if s.scams == nil || len(links) == 0 {
		return nil
	}
	if g, ok := s.flags.(posts.GloballyOffChecker); s.flags == nil || (ok && g.GloballyOff(posts.StoryFlagName)) {
		return nil
	}
	id, err := s.scams.MatchScam(ctx, posts.PostLinkKeys(strings.Join(links, "\n")))
	if err != nil {
		logger.SetRequestField(ctx, "scam_link_check_failed", true)
		return nil
	}
	if id != "" {
		logger.SetRequestField(ctx, "scam_link_matched", true)
		return apierr.New(connect.CodeFailedPrecondition, commonv1.ErrorReason_ERROR_REASON_UNSPECIFIED,
			"this article links to a page flagged as a scam: remove the link to save").WithMeta("reason", reasonScamLink)
	}
	return nil
}
