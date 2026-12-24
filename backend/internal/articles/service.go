package articles

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"cloud.google.com/go/firestore"
	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/timestamppb"

	av "github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1"
	"github.com/dzeroth/dzeroth/backend/gen/dzeroth/articles/v1/articlesv1connect"
	pv "github.com/dzeroth/dzeroth/backend/gen/dzeroth/posts/v1"
	"github.com/dzeroth/dzeroth/backend/internal/posts"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/apierr"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/authn"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/idempotency"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/limits"
	"github.com/dzeroth/dzeroth/backend/pkg/platform/logger"
)

// Server uses the existing posts capability and protected Connect interceptor
// chain. Publication freezes the draft, then atomically finalizes it with the
// root post through a trusted claim. Root creation reuses normal post
// ownership/media validation and timeline events.
type Server struct {
	articlesv1connect.UnimplementedArticleServiceHandler
	repo             repository
	posts            posts.Service
	audience         Audience
	flags            posts.FlagChecker
	now              func() time.Time
	resolveCover     func(context.Context, string, string) (string, error)
	publishingAccess func(context.Context, string) error
	images           ImageResolver
	attacher         ImageAttacher
	editor           posts.ArticleEditor
	// stories hydrates the article post's Full Story (its scam warning) on every read (SetStorySummaries); scams refuses
	// an update that adds a link on the scam-link list (SetScamLinks). nil: neither.
	stories posts.StorySummaries
	scams   posts.ScamLinks
}

// SetStorySummaries wires Post.story on the article's post (apiserver, Full Story).
func (s *Server) SetStorySummaries(st posts.StorySummaries) { s.stories = st }

// SetScamLinks wires the scam-link check of UpdateArticle (apiserver, Full Story).
func (s *Server) SetScamLinks(l posts.ScamLinks) { s.scams = l }

// WithImages wires inline image blocks: resolver answers reads (nil leaves images out of every response), attacher claims
// them at publication (nil fails a publication that has images, closed). Both come from media in apiserver.
func (s *Server) WithImages(resolver ImageResolver, attacher ImageAttacher) *Server {
	s.images, s.attacher = resolver, attacher
	return s
}

// WithPublishingAccess is a server-injected entitlement check. Nil fails closed
// for new publication; completed replays remain reads under the audience rules.
func (s *Server) WithPublishingAccess(check func(context.Context, string) error) *Server {
	s.publishingAccess = check
	return s
}

// Audience is the authorized-read seam: posts.Service.GetForViewer delegates
// to the canonical posts.Audience predicate, including blocks and moderation.
// Article bodies are never returned to another viewer without this check.
type Audience interface {
	GetForViewer(context.Context, string, string) (*posts.Post, error)
}

var _ Audience = (posts.Service)(nil)

func NewServer(client *firestore.Client, p posts.Service, f posts.FlagChecker, coverResolver ...func(context.Context, string, string) (string, error)) *Server {
	s := &Server{repo: &firestoreRepo{client}, posts: p, audience: p, flags: f, now: time.Now, editor: posts.EditorOf(p)}
	if len(coverResolver) > 0 {
		s.resolveCover = coverResolver[0]
	}
	return s
}
func (s *Server) draftWire(ctx context.Context, a *record) *av.Article {
	out := s.wire(a)
	if a.CoverMediaID != "" && s.resolveCover != nil && s.flags != nil && s.flags.Enabled(a.AuthorID, "media") {
		if url, err := s.resolveCover(ctx, a.AuthorID, a.CoverMediaID); err == nil {
			out.CoverUrl = url
		}
	}
	s.withImages(ctx, out, a, "")
	return out
}

// withImages sets out.Images: the article's inline images the author or reader can be shown, in body order. postID "" is
// an unpublished article's draft; a published article passes its root post. A failed resolution leaves the images out (the
// article still reads, and each block shows its placeholder), so an outage here never fails the read. Unusable images are
// absent by design (deleted, withheld, retired, marked).
func (s *Server) withImages(ctx context.Context, out *av.Article, a *record, postID string) {
	ids := imageIDsOf(a.Body)
	if s.images == nil || len(ids) == 0 {
		return
	}
	refs, err := s.images.ResolveArticleImages(ctx, a.AuthorID, postID, ids)
	if err != nil {
		// The resolver's error can name media documents under the author's uid: scrubbed before it is logged.
		slog.WarnContext(ctx, "article_images_unresolved", "article_id", a.ID, "error", logger.ScrubErr(err, a.AuthorID).Error())
		return
	}
	for _, id := range ids {
		if ref, ok := refs[id]; ok && ref != nil {
			out.Images = append(out.Images, ref)
		}
	}
}
func (s *Server) guard(ctx context.Context) (string, error) {
	if err := posts.GuardFeature(ctx, s.flags); err != nil {
		return "", err
	}
	uid, _ := authn.UIDFromContext(ctx)
	return uid, nil
}
func validArticleID(id string) error {
	if !validID.MatchString(id) {
		return apierr.Validation("article_id", "invalid article id")
	}
	return nil
}
func own(a *record, uid string) error {
	if a == nil || a.AuthorID != uid {
		return missing()
	}
	return nil
}

// stalePublishLockTTL is how long an unfinished PendingKey lock blocks editing, deleting, or re-publishing under a
// new key. It exceeds Cloud Run's 30 s request timeout with generous margin; because publicationClaim.Publish sets
// Published=true atomically inside the root post transaction and verifies Revision+PendingKey, an unpublished draft
// past this TTL is guaranteed not to have committed a post.
const stalePublishLockTTL = 2 * time.Minute

func (s *Server) isStalePending(a *record) bool {
	return a != nil && !a.Published && a.PendingKey != "" && !a.PendingAt.IsZero() && s.now().UTC().Sub(a.PendingAt) >= stalePublishLockTTL
}

func (s *Server) wire(a *record) *av.Article {
	out := wire(a)
	if s.isStalePending(a) {
		out.PublicationPending = false
	}
	return out
}

func wire(a *record) *av.Article {
	excerpt := a.Excerpt
	if excerpt == "" && a.Body != "" {
		excerpt = excerptOf(a.Body)
	}
	out := &av.Article{ArticleId: a.ID, AuthorId: a.AuthorID, Revision: a.Revision, Title: a.Title, BodyJson: a.Body, CoverMediaId: a.CoverMediaID, PostId: a.PostID, UpdatedAt: timestamppb.New(a.UpdatedAt), PublicationPending: a.PendingKey != "" && !a.Published, PublicationCaption: a.Caption, PublicationReplyPolicy: pv.ReplyPolicy(a.ReplyPolicy), Excerpt: excerpt}
	if a.EditedAt != nil {
		out.EditedAt = timestamppb.New(*a.EditedAt)
	}
	return out
}

// audienceErr maps an Audience refusal. Every visibility refusal (missing, deleted, hidden, blocked or
// non-ACTIVE author) arrives as the one posts NOT_FOUND and becomes the article's NOT_FOUND, so a reader
// cannot probe which one applied. Anything else (an outage, an internal failure, a cancelled or expired
// request) propagates: answering NOT_FOUND would tell the client a published article is gone.
func audienceErr(err error) error {
	if errors.Is(err, posts.ErrNotFound) || apierr.ToConnect(err).Code() == connect.CodeNotFound {
		return missing()
	}
	return fmt.Errorf("articles: authorize article read: %w", err)
}

// postWire is the article's post for uid, with its Full Story summary (a scam warning on the article shows as on any
// post: Full Story audit P1-4).
func (s *Server) postWire(ctx context.Context, p *posts.Post, uid string) *pv.PostView {
	return posts.ToView(p, posts.HydrateStories(ctx, s.flags, s.stories, posts.ViewerSet{}, p), uid)
}
func cover(a *av.Article, p *posts.Post) {
	if a.CoverMediaId != "" && len(p.Media) > 0 {
		a.CoverUrl = p.Media[0].URL
	}
}

func (s *Server) GetArticle(ctx context.Context, req *connect.Request[av.GetArticleRequest]) (*connect.Response[av.GetArticleResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	id := req.Msg.GetArticleId()
	if err = validArticleID(id); err != nil {
		return nil, err
	}
	a, err := s.repo.get(ctx, id)
	if err != nil {
		return nil, err
	}
	out := &av.GetArticleResponse{}
	if a.Published {
		p, e := s.audience.GetForViewer(ctx, uid, a.PostID)
		if e != nil {
			return nil, audienceErr(e)
		}
		out.Post = s.postWire(ctx, p, uid)
		out.Article = wire(a)
		cover(out.Article, p)
		s.withImages(ctx, out.Article, a, a.PostID)
	} else {
		if err = own(a, uid); err != nil {
			return nil, err
		}
		out.Article = s.draftWire(ctx, a)
	}
	return connect.NewResponse(out), nil
}
func (s *Server) SaveArticle(ctx context.Context, req *connect.Request[av.SaveArticleRequest]) (*connect.Response[av.SaveArticleResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	in := req.Msg.GetArticle()
	if in == nil {
		return nil, apierr.Validation("article", "article is required")
	}
	if err = validArticleID(in.GetArticleId()); err != nil {
		return nil, err
	}
	info, err := inspectContent(in.GetTitle(), in.GetBodyJson(), false)
	if err != nil {
		return nil, err
	}
	if in.GetCoverMediaId() != "" && !validID.MatchString(in.GetCoverMediaId()) {
		return nil, apierr.Validation("cover_media_id", "invalid media id")
	}
	if in.GetCoverMediaId() != "" && slices.Contains(info.ImageIDs, in.GetCoverMediaId()) {
		return nil, apierr.Validation("cover_media_id", "a cover image cannot also be an inline image")
	}
	// Only images this save adds are checked (owned, usable, unattached): an image the draft already holds is kept as it
	// is, so a later withdrawal never locks the draft. The read is before the transaction; the revision check inside it
	// makes the stored set the one read here.
	if err = s.checkNewImages(ctx, uid, in.GetArticleId(), info.ImageIDs); err != nil {
		return nil, err
	}
	a, err := s.repo.saveDraft(ctx, in.GetArticleId(), uid, func(current *record, drafts func() (int, error)) (*record, error) {
		if current == nil {
			if req.Msg.GetExpectedRevision() != 0 {
				return nil, conflict()
			}
			// Only a new draft id counts against the cap; an existing draft is always saved.
			n, e := drafts()
			if e != nil {
				return nil, e
			}
			if n >= maxDraftsPerAuthor {
				return nil, draftLimit()
			}
			current = &record{ID: in.GetArticleId(), AuthorID: uid}
		}
		if e := own(current, uid); e != nil {
			return nil, e
		}
		if current.Published || (current.PendingKey != "" && !s.isStalePending(current)) {
			return nil, locked()
		}
		if current.Revision != req.Msg.GetExpectedRevision() {
			return nil, conflict()
		}
		next := *current
		next.PendingKey = ""
		next.PendingAt = time.Time{}
		next.Caption = ""
		next.ReplyPolicy = 0
		next.Title = in.GetTitle()
		next.Body = in.GetBodyJson()
		next.Excerpt = info.Excerpt
		next.CoverMediaID = in.GetCoverMediaId()
		next.ImageMediaIDs = info.ImageIDs
		next.Revision++
		next.UpdatedAt = s.now().UTC()
		return &next, nil
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&av.SaveArticleResponse{Article: s.draftWire(ctx, a)}), nil
}

// checkNewImages applies the save rules to the inline images a save adds to the draft id: with FEATURE_ARTICLE_IMAGES off
// a save may not add one (it may keep the ones already there, so an author's images survive the flag); with it on each new
// image must be the author's, usable, unattached and not a GIF. A draft that does not exist yet holds nothing, so every
// image it names is new.
func (s *Server) checkNewImages(ctx context.Context, uid, id string, imageIDs []string) error {
	if len(imageIDs) == 0 {
		return nil
	}
	var stored []string
	cur, err := s.repo.get(ctx, id)
	switch {
	case err == nil:
		if cur.AuthorID != uid {
			return missing()
		}
		stored = imageIDsOf(cur.Body)
	case connect.CodeOf(err) != connect.CodeNotFound:
		return err
	}
	var added []string
	for _, imageID := range imageIDs {
		if !slices.Contains(stored, imageID) {
			added = append(added, imageID)
		}
	}
	if len(added) == 0 {
		return nil
	}
	if !s.imagesEnabled(uid) {
		return apierr.Validation("body", "inline images are not available for this account yet")
	}
	if s.images == nil {
		return connect.NewError(connect.CodeUnavailable, errors.New("article image verification unavailable"))
	}
	usable, err := s.images.ResolveArticleImages(ctx, uid, "", added)
	if err != nil {
		return fmt.Errorf("articles: verify images: %w", err)
	}
	if len(usable) != len(added) {
		return ErrImageNotReady
	}
	return nil
}

func (s *Server) imagesEnabled(uid string) bool {
	return s.flags != nil && s.flags.Enabled(uid, "article_images")
}

func (s *Server) ListArticles(ctx context.Context, req *connect.Request[av.ListArticlesRequest]) (*connect.Response[av.ListArticlesResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	after, err := s.listAfter(ctx, uid, req.Msg.GetPageToken())
	if err != nil {
		return nil, err
	}
	n := limits.ClampPageSize(req.Msg.GetPageSize())
	rows, err := s.repo.list(ctx, uid, req.Msg.GetPublished(), n, after)
	if err != nil {
		return nil, err
	}
	out := &av.ListArticlesResponse{}
	for _, a := range rows {
		// A page carries excerpts, never bodies (a full page of 180 KB bodies would be ~9 MB); readers and the
		// editor open an article with GetArticle.
		row := s.wire(a)
		row.BodyJson = ""
		out.Articles = append(out.Articles, row)
	}
	if len(rows) == n {
		out.NextPageToken = encodeListCursor(rows[len(rows)-1])
	}
	if req.Msg.GetPublished() {
		s.withPosts(ctx, out, uid)
	} else {
		s.withDraftCovers(ctx, out, uid)
	}
	if after == nil {
		out.DraftCount = s.countOf(ctx, uid, false)
		out.PublishedCount = s.countOf(ctx, uid, true)
	}
	return connect.NewResponse(out), nil
}

// withPosts adds the root posts of a published page in one batch. The list is whole without them: a failure is logged.
func (s *Server) withPosts(ctx context.Context, out *av.ListArticlesResponse, uid string) {
	ids := make([]string, 0, len(out.Articles))
	for _, a := range out.Articles {
		if a.PostId != "" {
			ids = append(ids, a.PostId)
		}
	}
	if len(ids) == 0 {
		return
	}
	found, err := s.posts.GetMany(ctx, ids)
	if err != nil {
		slog.WarnContext(ctx, "article_list_posts_unresolved", "error", logger.ScrubErr(err, uid).Error())
		return
	}
	for _, id := range ids {
		if p := found[id]; p != nil && p.AuthorID == uid {
			out.Posts = append(out.Posts, posts.ToView(p, posts.ViewerSet{}, uid))
		}
	}
}

// withDraftCovers sets cover_url (the thumbnail) on a page of drafts in one batch; a cover that is gone or not usable
// leaves it empty, as opening the draft does.
func (s *Server) withDraftCovers(ctx context.Context, out *av.ListArticlesResponse, uid string) {
	if s.images == nil || s.flags == nil || !s.flags.Enabled(uid, "media") {
		return
	}
	var ids []string
	for _, a := range out.Articles {
		if a.CoverMediaId != "" {
			ids = append(ids, a.CoverMediaId)
		}
	}
	if len(ids) == 0 {
		return
	}
	refs, err := s.images.ResolveArticleImages(ctx, uid, "", ids)
	if err != nil {
		slog.WarnContext(ctx, "article_list_covers_unresolved", "error", logger.ScrubErr(err, uid).Error())
		return
	}
	for _, a := range out.Articles {
		if ref := refs[a.CoverMediaId]; ref != nil {
			a.CoverUrl = ref.ThumbUrl
		}
	}
}

// countOf is nil when the count could not be read.
func (s *Server) countOf(ctx context.Context, uid string, published bool) *int32 {
	n, err := s.repo.count(ctx, uid, published)
	if err != nil {
		slog.WarnContext(ctx, "article_count_failed", "error", logger.ScrubErr(err, uid).Error())
		return nil
	}
	c := int32(n) // #nosec G115 -- an author's own articles
	return &c
}

// listAfter reads a ListArticles page token: nil for the first page. A token of the old id-ordered list (a bare
// article id, held by a client across a deploy) continues after that article in the new order; one naming an article
// that is gone or not the caller's is refused, and the client starts the list again.
func (s *Server) listAfter(ctx context.Context, uid, token string) (*listCursor, error) {
	if token == "" {
		return nil, nil
	}
	c, legacy, err := decodeListCursor(token)
	if err != nil {
		return nil, apierr.Validation("page_token", "invalid article cursor")
	}
	if !legacy {
		return c, nil
	}
	a, err := s.repo.get(ctx, token)
	if err != nil || a.AuthorID != uid {
		return nil, apierr.Validation("page_token", "invalid article cursor")
	}
	return &listCursor{UpdatedAt: a.UpdatedAt, ID: a.ID}, nil
}

func (s *Server) DeleteArticle(ctx context.Context, req *connect.Request[av.DeleteArticleRequest]) (*connect.Response[av.DeleteArticleResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	id := req.Msg.GetArticleId()
	if err = validArticleID(id); err != nil {
		return nil, err
	}
	// Published articles are deleted through their root post, then their body.
	a, err := s.repo.get(ctx, id)
	if err != nil {
		return nil, err
	}
	if err = own(a, uid); err != nil {
		return nil, err
	}
	if a.Revision != req.Msg.GetExpectedRevision() {
		return nil, conflict()
	}
	if a.PendingKey != "" && !a.Published && !s.isStalePending(a) {
		return nil, locked()
	}
	if a.Published {
		sum := sha256.Sum256([]byte("article-delete:" + uid + ":" + id))
		if err = s.posts.Delete(ctx, uid, hex.EncodeToString(sum[:16]), a.PostID); err != nil {
			return nil, err
		}
	}
	_, err = s.repo.change(ctx, id, func(current *record) (*record, error) {
		if current == nil && a.Published {
			// The post_delete job's articles step already removed the record of the root deleted above.
			return nil, nil
		}
		if e := own(current, uid); e != nil {
			return nil, e
		}
		if current.Revision != req.Msg.GetExpectedRevision() {
			return nil, conflict()
		}
		if (current.PendingKey != "" && !current.Published && !s.isStalePending(current)) || current.Published != a.Published {
			return nil, locked()
		}
		return nil, nil
	})
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(&av.DeleteArticleResponse{}), nil
}
func (s *Server) PublishArticle(ctx context.Context, req *connect.Request[av.PublishArticleRequest]) (*connect.Response[av.PublishArticleResponse], error) {
	uid, err := s.guard(ctx)
	if err != nil {
		return nil, err
	}
	m := req.Msg
	id := m.GetArticleId()
	if err = validArticleID(id); err != nil {
		return nil, err
	}
	if !idempotency.KeyFormatValid(m.GetIdempotencyKey()) {
		return nil, apierr.Validation("idempotency_key", "invalid publication key")
	}
	// Validate caption before freezing. Create performs the authoritative text,
	// reply-policy and verified-account checks before committing a post.
	if len([]rune(m.GetCaption())) > 280 {
		return nil, apierr.Validation("caption", "caption is too long")
	}
	current, err := s.repo.get(ctx, id)
	if err != nil {
		return nil, err
	}
	if err = own(current, uid); err != nil {
		return nil, err
	}
	publicationVerified := false
	// Avoid a provider call for completed reads, but the transaction below must
	// independently confirm that this is still a completed publication.
	if !current.Published || current.PendingKey != m.GetIdempotencyKey() {
		if s.publishingAccess == nil {
			// Billing is not configured: nobody can be verified as Plus, which is the same answer as Free.
			return nil, apierr.SubscriptionRequired("articles")
		}
		if err = s.publishingAccess(ctx, uid); err != nil {
			return nil, err
		}
		publicationVerified = true
	}
	a, err := s.repo.change(ctx, id, func(current *record) (*record, error) {
		if e := own(current, uid); e != nil {
			return nil, e
		}
		if current.Revision != m.GetExpectedRevision() {
			return nil, conflict()
		}
		// A delete/recreate (including the same ID and revision) must never
		// inherit the old article's exemption. No network I/O inside retries.
		if !current.Published && !publicationVerified {
			return nil, conflict()
		}
		if current.PendingKey != "" {
			if current.PendingKey == m.GetIdempotencyKey() && current.Caption == m.GetCaption() && current.ReplyPolicy == int32(m.GetReplyPolicy()) {
				return current, nil
			}
			if current.Published || !s.isStalePending(current) {
				return nil, locked()
			}
		}
		if current.Published {
			return nil, locked()
		}
		if _, e := validateContent(current.Title, current.Body, true); e != nil {
			return nil, e
		}
		next := *current
		next.PendingKey = m.GetIdempotencyKey()
		next.PendingAt = s.now().UTC()
		next.Caption = m.GetCaption()
		next.ReplyPolicy = int32(m.GetReplyPolicy())
		return &next, nil
	})
	if err != nil {
		return nil, err
	}
	if a.Published {
		p, e := s.audience.GetForViewer(ctx, uid, a.PostID)
		if e != nil {
			return nil, e
		}
		article := wire(a)
		cover(article, p)
		s.withImages(ctx, article, a, a.PostID)
		return connect.NewResponse(&av.PublishArticleResponse{Article: article, Post: s.postWire(ctx, p, uid)}), nil
	}
	info, _ := inspectContent(a.Title, a.Body, true)
	text := a.Caption
	if text == "" {
		text = a.Title
	}
	sum := sha256.Sum256([]byte(fmt.Sprintf("article:%s:%s:%d:%s", uid, id, a.Revision, a.PendingKey)))
	in := posts.CreateInput{IdempotencyKey: hex.EncodeToString(sum[:]), Text: text, ReplyPolicy: a.ReplyPolicy, ReplyAudienceEnabled: s.flags != nil && s.flags.Enabled(uid, "reply_audience"), Article: &posts.ArticlePreview{ArticleID: id, Title: a.Title, Excerpt: info.Excerpt, ReadMinutes: readMinutes(info.Words)}}
	in.ArticleLinks = info.Links
	in.ArticlePublication = &publicationIntent{repo: s.repo, expected: a, now: s.now().UTC(), uid: uid, images: s.attacher}
	if a.CoverMediaID != "" {
		in.MediaIDs = []string{a.CoverMediaID}
		in.MediaEnabled = s.flags != nil && s.flags.Enabled(uid, "media")
	}
	p, err := s.posts.Create(ctx, uid, in)
	if err != nil {
		// Definitive rejections have no post commit; allow the author to fix drafts. Run unlock on WithoutCancel so a
		// disconnecting client cannot leave the draft locked.
		switch apierr.ToConnect(err).Code() {
		case connect.CodeInvalidArgument, connect.CodePermissionDenied, connect.CodeFailedPrecondition, connect.CodeResourceExhausted:
			unlockCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
			_, unlockErr := s.repo.change(unlockCtx, id, func(current *record) (*record, error) {
				if current == nil || current.Published || current.PendingKey != a.PendingKey {
					return current, nil
				}
				next := *current
				next.PendingKey = ""
				next.PendingAt = time.Time{}
				return &next, nil
			})
			cancel()
			if unlockErr != nil {
				slog.WarnContext(ctx, "article_publish_unlock_failed", "article_id", id, "error", logger.ScrubErr(unlockErr, uid).Error())
			}
		}
		return nil, err
	}
	// The trusted claim finalized this record in the root post transaction.
	a.Published = true
	a.PostID = p.ID
	a.UpdatedAt = s.now().UTC()
	article := wire(a)
	cover(article, p)
	s.withImages(ctx, article, a, a.PostID)
	return connect.NewResponse(&av.PublishArticleResponse{Article: article, Post: s.postWire(ctx, p, uid)}), nil
}
